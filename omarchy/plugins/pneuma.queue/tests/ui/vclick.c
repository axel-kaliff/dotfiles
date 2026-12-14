// Test-only virtual pointer for the nested harness compositor.
// usage: vclick <output-name> <x> <y> [click|middle|move|wheel <dy>]   (x, y logical, on that output)
#include <linux/input-event-codes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include "vp-client.h"

static struct wl_seat *seat;
static struct zwlr_virtual_pointer_manager_v1 *manager;
static struct wl_output *outputs[8];
static char names[8][64];
static int widths[8], heights[8], scales[8];
static int n_outputs;

static void out_geometry(void *d, struct wl_output *o, int32_t x, int32_t y, int32_t pw, int32_t ph, int32_t sp,
                         const char *make, const char *model, int32_t t) {}
static void out_mode(void *d, struct wl_output *o, uint32_t flags, int32_t w, int32_t h, int32_t r) {
  int i = (int)(intptr_t)d;
  if (flags & WL_OUTPUT_MODE_CURRENT) { widths[i] = w; heights[i] = h; }
}
static void out_done(void *d, struct wl_output *o) {}
static void out_scale(void *d, struct wl_output *o, int32_t s) { scales[(int)(intptr_t)d] = s; }
static void out_name(void *d, struct wl_output *o, const char *name) {
  snprintf(names[(int)(intptr_t)d], 64, "%s", name);
}
static void out_desc(void *d, struct wl_output *o, const char *desc) {}
static const struct wl_output_listener out_listener = {out_geometry, out_mode, out_done, out_scale, out_name, out_desc};

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t version) {
  if (!strcmp(iface, wl_seat_interface.name)) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
  else if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name))
    manager = wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, 2);
  else if (!strcmp(iface, wl_output_interface.name) && n_outputs < 8) {
    outputs[n_outputs] = wl_registry_bind(r, name, &wl_output_interface, 4);
    wl_output_add_listener(outputs[n_outputs], &out_listener, (void *)(intptr_t)n_outputs);
    n_outputs++;
  }
}
static void global_remove(void *d, struct wl_registry *r, uint32_t name) {}
static const struct wl_registry_listener reg_listener = {global, global_remove};

static uint32_t now_ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

int main(int argc, char **argv) {
  if (argc < 4) { fprintf(stderr, "usage: vclick <output> <x> <y> [click|middle|move|wheel <dy>]\n"); return 2; }
  struct wl_display *display = wl_display_connect(NULL);
  if (!display) { fprintf(stderr, "no display\n"); return 1; }
  struct wl_registry *registry = wl_display_get_registry(display);
  wl_registry_add_listener(registry, &reg_listener, NULL);
  wl_display_roundtrip(display);
  wl_display_roundtrip(display);
  int idx = -1;
  for (int i = 0; i < n_outputs; i++) if (!strcmp(names[i], argv[1])) idx = i;
  if (!manager || !seat || idx < 0) { fprintf(stderr, "missing manager/seat/output\n"); return 1; }
  struct zwlr_virtual_pointer_v1 *p =
      zwlr_virtual_pointer_manager_v1_create_virtual_pointer_with_output(manager, seat, outputs[idx]);
  int scale = scales[idx] > 0 ? scales[idx] : 1;
  // Extents in logical units; the compositor maps x/extent onto the output box.
  double lw = atof(getenv("VCLICK_LW") ? getenv("VCLICK_LW") : "0");
  double lh = atof(getenv("VCLICK_LH") ? getenv("VCLICK_LH") : "0");
  if (lw <= 0) lw = widths[idx] / (double)scale;
  if (lh <= 0) lh = heights[idx] / (double)scale;
  uint32_t ext_w = 100000, ext_h = 100000;
  uint32_t x = (uint32_t)(atof(argv[2]) / lw * ext_w), y = (uint32_t)(atof(argv[3]) / lh * ext_h);
  zwlr_virtual_pointer_v1_motion_absolute(p, now_ms(), x, y, ext_w, ext_h);
  zwlr_virtual_pointer_v1_frame(p);
  wl_display_roundtrip(display);
  usleep(60000);
  const char *action = argc > 4 ? argv[4] : "click";
  if (!strcmp(action, "click") || !strcmp(action, "middle")) {
    uint32_t button = !strcmp(action, "middle") ? BTN_MIDDLE : BTN_LEFT;
    zwlr_virtual_pointer_v1_button(p, now_ms(), button, WL_POINTER_BUTTON_STATE_PRESSED);
    zwlr_virtual_pointer_v1_frame(p);
    wl_display_roundtrip(display);
    usleep(40000);
    zwlr_virtual_pointer_v1_button(p, now_ms(), button, WL_POINTER_BUTTON_STATE_RELEASED);
    zwlr_virtual_pointer_v1_frame(p);
  } else if (!strcmp(action, "wheel") && argc > 5) {
    zwlr_virtual_pointer_v1_axis(p, now_ms(), WL_POINTER_AXIS_VERTICAL_SCROLL, wl_fixed_from_double(atof(argv[5])));
    zwlr_virtual_pointer_v1_frame(p);
  }
  wl_display_roundtrip(display);
  usleep(30000);
  zwlr_virtual_pointer_v1_destroy(p);
  wl_display_roundtrip(display);
  wl_display_disconnect(display);
  return 0;
}
