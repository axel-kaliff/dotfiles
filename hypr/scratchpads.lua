-- Scratchpads: named special workspaces that launch their own app.
--
-- `on_created_empty` runs the command the first time the special workspace is
-- summoned, and Hyprland destroys a special workspace once its last window
-- closes (misc.close_special_on_empty), so the next toggle spawns the app
-- again. No launcher script and no window bookkeeping; the window rule only
-- makes sure a fresh instance lands in the pad rather than on the workspace
-- that happened to be focused.

-- Music. The stock Music key runs omarchy-launch-spotify, which looks for
-- /usr/bin/spotify and otherwise opens the Arch installer; on pneuma Spotify
-- is the flatpak.
hl.workspace_rule({
  workspace = "special:music",
  on_created_empty = "uwsm-app -- flatpak run com.spotify.Client",
})
o.window("(?i).*spotify.*", { workspace = "special:music silent" })

hl.unbind("SUPER + SHIFT + M") -- was: Music (omarchy-launch-spotify)
o.bind("SUPER + SHIFT + M", "Music", hl.dsp.workspace.toggle_special("music"))

-- Four fingers down pulls the music pad over the desktop; the existing
-- four-finger horizontal swipe keeps switching workspaces.
hl.gesture({ fingers = 4, direction = "down", action = "special", workspace_name = "music" })

-- Agents. A drop-down under the top bar, right-aligned under the bar button
-- (pneuma.orchestrator): a floating zellij session on r2d2 in its own Ghostty
-- instance. --class gives the Wayland app id the rule matches (a single-instance
-- ghostty would ignore it). SUPER + A is Select all, so the key carries ALT.
hl.workspace_rule({
  workspace = "special:agents",
  on_created_empty = "uwsm-app -- ghostty --gtk-single-instance=false --class=pneuma.agents -e fish -c 'zj remote r2d2 agents'",
})
o.window("^pneuma\\.agents$", {
  workspace = "special:agents silent",
  float = true,
  size = { "monitor_w*0.5", "monitor_h*0.6" },
  move = { "monitor_w*0.5-16", 34 },
})

o.bind("SUPER + ALT + A", "Agents", hl.dsp.workspace.toggle_special("agents"))
