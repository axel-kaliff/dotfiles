-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding by unbinding it first, then binding the key again.
-- This example changes SUPER+SPACE from the launcher to the Omarchy root menu.
-- hl.unbind("SUPER + SPACE")
-- o.bind("SUPER + SPACE", "Omarchy menu", "omarchy-menu toggle root")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- Vim-style window navigation: SUPER + h/j/k/l focuses, + SHIFT moves.
-- Displaced defaults move to the same key with ALT added. SUPER + ALT + K was
-- already the terminal-multiplexer cheatsheet, so the Omarchy keybindings menu
-- takes SHIFT + ALT.
hl.unbind("SUPER + J") -- was: Toggle window split
hl.unbind("SUPER + K") -- was: Keybindings
hl.unbind("SUPER + L") -- was: Toggle workspace layout

o.bind("SUPER + ALT + J", "Toggle window split", hl.dsp.layout("togglesplit"))
o.bind("SUPER + SHIFT + ALT + K", "Keybindings", "omarchy-menu-keybindings")
hl.unbind("SUPER + ALT + L") -- was: Cycle workspace layout back
o.bind("SUPER + ALT + L", "Toggle workspace layout", "omarchy-hyprland-workspace-layout-toggle")

-- Cheat sheet on SUPER + ALT + K shows zellij, not tmux -- zellij is the
-- multiplexer here. Rendered from ~/.config/zellij/CHEATSHEET.md, which is the
-- same file the dotfiles repo carries.
hl.unbind("SUPER + ALT + K") -- was: Tmux keybindings
o.bind("SUPER + ALT + K", "Zellij keybindings",
  os.getenv("HOME") .. "/.config/hypr/bin/omarchy-menu-zellij-keybindings")

o.bind("SUPER + H", "Focus on left window", hl.dsp.focus({ direction = "l" }))
o.bind("SUPER + J", "Focus on below window", hl.dsp.focus({ direction = "d" }))
o.bind("SUPER + K", "Focus on above window", hl.dsp.focus({ direction = "u" }))
o.bind("SUPER + L", "Focus on right window", hl.dsp.focus({ direction = "r" }))

-- Focus moves between tiles, and a stack is one tile -- so on a workspace whose
-- only tile is a stack, SUPER + direction has nowhere to go and does nothing.
-- This makes it step through the stack's tabs first and leave the stack at its
-- edges, which is what SUPER + SHIFT + direction does for moving a window.
hl.config({ binds = { movefocus_cycles_groupfirst = true } })

-- SUPER + SHIFT + direction moves a window the same way whether or not it is
-- in a stack: between the tabs while there is one to trade places with, and in
-- or out of the stack at its edges.
--
-- No single dispatcher does that. `window.move` takes an undocumented
-- `group_aware` flag -- the old movewindoworgroup -- which moves a window into
-- a stack, out of one, or plainly moves it, but never reorders tabs.
-- `group.move_window` only reorders, and wraps around the ends. So the tab the
-- window sits on decides which of the two runs.
local function move_window(direction)
  return function()
    local window = hl.get_active_window()
    local stack = window and window.group

    if stack and stack.size > 1 then
      local horizontal = direction == "l" or direction == "r"
      local index = stack.current_index

      -- Tabs run left to right, so only horizontal moves trade places with a
      -- neighbouring tab. Guarded at both ends because group.move_window
      -- wraps: unguarded, a move off the first tab would jump to the last
      -- instead of leaving the stack.
      if horizontal and direction == "l" and index > 1 then
        return hl.dispatch(hl.dsp.group.move_window({ forward = false }))
      end
      if horizontal and direction == "r" and index < stack.size then
        return hl.dispatch(hl.dsp.group.move_window({ forward = true }))
      end

      -- Leaving. `group_aware` hands the window to whatever tile lies in that
      -- direction, which throws it across the screen into a neighbour's column
      -- and leaves the stack holding all its old space. Leaving with no
      -- direction instead splits the stack's own tile, so the window stays
      -- beside it; the split then has to be pointed the right way. dwindle
      -- divides a tile along its longer side and, at force_split = 2, puts the
      -- new window second -- so the axis is flipped when it disagrees with the
      -- direction, and the window is swapped past the stack when the direction
      -- asks for the first side.
      local tile_is_wide = window.size.x > window.size.y
      hl.dispatch(hl.dsp.window.move({ out_of_group = true }))
      if horizontal ~= tile_is_wide then
        hl.dispatch(hl.dsp.layout("togglesplit"))
      end
      if direction == "l" or direction == "u" then
        hl.dispatch(hl.dsp.window.swap({ direction = direction }))
      end
      return
    end

    hl.dispatch(hl.dsp.window.move({ direction = direction, group_aware = true }))
  end
end

-- Both key sets swapped before, and a swap knows nothing about stacks: aimed
-- at one it trades places with the whole stack instead of joining it.
hl.unbind("SUPER + SHIFT + LEFT")  -- was: Swap window to the left
hl.unbind("SUPER + SHIFT + RIGHT") -- was: Swap window to the right
hl.unbind("SUPER + SHIFT + UP")    -- was: Swap window up
hl.unbind("SUPER + SHIFT + DOWN")  -- was: Swap window down

o.bind("SUPER + SHIFT + LEFT", "Move window left", move_window("l"))
o.bind("SUPER + SHIFT + RIGHT", "Move window right", move_window("r"))
o.bind("SUPER + SHIFT + UP", "Move window up", move_window("u"))
o.bind("SUPER + SHIFT + DOWN", "Move window down", move_window("d"))

o.bind("SUPER + SHIFT + H", "Move window left", move_window("l"))
o.bind("SUPER + SHIFT + J", "Move window down", move_window("d"))
o.bind("SUPER + SHIFT + K", "Move window up", move_window("u"))
o.bind("SUPER + SHIFT + L", "Move window right", move_window("r"))

-- Input language switching on SUPER + SHIFT + SPACE (cycles kb_layout, see
-- input.lua); the top-bar toggle it displaces moves to SUPER + SHIFT + T.
hl.unbind("SUPER + SHIFT + SPACE") -- was: Toggle top bar
hl.unbind("SUPER + SHIFT + T") -- was: Activity
o.bind_toggle("SUPER + SHIFT + T", "Toggle top bar", "bar")
o.bind("SUPER + SHIFT + SPACE", "Next keyboard layout", "hyprctl switchxkblayout all next")

-- File manager: flea where the image ships it (pneuma build/42-flea.sh), yazi elsewhere.
-- Nautilus stays installed as the GUI fallback -- it is still the xdg handler
-- for inode/directory, so "open containing folder" from other apps uses it.
hl.unbind("SUPER + SHIFT + F")       -- was: File manager (nautilus)
hl.unbind("SUPER + ALT + SHIFT + F") -- was: File manager cwd (nautilus-cwd)

local flea_file = io.open("/usr/bin/flea", "r")
if flea_file then
  flea_file:close()
  o.bind("SUPER + SHIFT + F", "File manager",
    'omarchy-launch-or-focus com.thisisgm.flea "flea --gui"')
  o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)",
    'flea --gui "$(omarchy-cmd-terminal-cwd)"')
else
  -- Persistent session: yazi-session restores the last instance's tabs
  -- (auto-saved on quit by the projects.yazi plugin, see yazi/init.lua).
  o.bind("SUPER + SHIFT + F", "File manager",
    "omarchy-launch-or-focus-tui --app-id=org.omarchy.yazi "
    .. os.getenv("HOME") .. "/.config/hypr/bin/yazi-session")
  o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)",
    os.getenv("HOME") .. "/.config/hypr/bin/yazi-cwd")
end

-- MX Keys screenshot button. The keyboard sends the Windows snipping-tool
-- combo (Left Win + Shift + S) in firmware; altwin:swap_lalt_lwin in input.lua
-- turns Left Win into Alt, so Hyprland actually sees ALT + SHIFT + S. Binding
-- SUPER + SHIFT + S instead would never fire (and is Google Maps by default).
o.bind("ALT + SHIFT + S", "Screenshot (MX Keys button)", "omarchy-capture-screenshot")

-- Jump to whichever window is asking for attention (urgent hint), or back to
-- the previous window when nothing is.
o.bind("SUPER + U", "Focus urgent window", hl.dsp.focus({ urgent_or_last = true }))

hl.config({
  binds = {
    -- SUPER + n on the workspace you are already on returns to the last one.
    workspace_back_and_forth = true,
    -- SUPER + h/j/k/l keep cycling windows behind a fullscreen one instead of
    -- being swallowed by it.
    movefocus_cycles_fullscreen = true,
  },
})

-- Resize mode: SUPER + R, then h/j/k/l grow the window towards that side
-- (held keys repeat), Escape or any other key leaves. The stock MINUS/EQUAL
-- chords still work; this is the vim-shaped route to the same thing. The OSD
-- shows the mode while it is on, so a stuck submap is never a mystery.
hl.bind("SUPER + R", hl.dsp.submap("resize"), { description = "Resize mode" })
hl.define_submap("resize", function()
  local step = 40
  hl.bind("h", hl.dsp.window.resize({ x = -step, y = 0, relative = true }), { repeating = true })
  hl.bind("j", hl.dsp.window.resize({ x = 0, y = step, relative = true }), { repeating = true })
  hl.bind("k", hl.dsp.window.resize({ x = 0, y = -step, relative = true }), { repeating = true })
  hl.bind("l", hl.dsp.window.resize({ x = step, y = 0, relative = true }), { repeating = true })
  hl.bind("escape", hl.dsp.submap("reset"))
  hl.bind("catchall", hl.dsp.submap("reset"))
end)

hl.on("keybinds.submap", function(name)
  if name == "resize" then
    hl.exec_cmd([[omarchy-shell -q osd show '{"icon":"⤢","message":"Resize  h j k l","duration":0}']])
  else
    hl.exec_cmd("omarchy-shell -q osd close")
  end
end)

-- Alt-Tab is a window switcher overlay (omarchy/plugins/pneuma.switcher):
-- windows most recent first with live thumbnails, macOS-style. Hyprland
-- forwards the keys as global shortcuts, including the release of Alt, which
-- lands on the highlighted window. Omarchy's cycle-and-raise binds move
-- aside; SUPER + h/j/k/l already do the spatial version.
hl.unbind("ALT + TAB")         -- was: Focus on next window; Reveal active window on top
hl.unbind("ALT + SHIFT + TAB") -- was: Focus on previous window; Reveal active window on top
o.bind("ALT + TAB", "Window switcher", hl.dsp.global("pneuma-switcher:next"))
o.bind("ALT + SHIFT + TAB", "Window switcher (back)", hl.dsp.global("pneuma-switcher:prev"))
hl.bind("ALT + Alt_L", hl.dsp.global("pneuma-switcher:commit"), { release = true })

-- Pruned and de-branded defaults. The menu keys keep their commands under a
-- plain name; tmux and Grok go; email and calendar are Thunderbird (flatpak)
-- through hypr/bin/thunderbird instead of the HEY web apps.
hl.unbind("SUPER + SPACE")            -- was: Omarchy menu
hl.unbind("SUPER + SHIFT + code:201") -- was: Omarchy menu
hl.unbind("SUPER + ALT + RETURN")     -- was: Tmux
hl.unbind("SUPER + SHIFT + ALT + A")  -- was: Grok
hl.unbind("SUPER + SHIFT + E")        -- was: Email (HEY)
hl.unbind("SUPER + SHIFT + ALT + E")  -- was: New email (HEY)
hl.unbind("SUPER + SHIFT + C")        -- was: Calendar (HEY)
o.bind("SUPER + SPACE", "Menu", "omarchy-menu toggle")
o.bind("SUPER + SHIFT + code:201", "Menu", "omarchy-menu toggle root")

local thunderbird = os.getenv("HOME") .. "/.config/hypr/bin/thunderbird"
o.bind("SUPER + SHIFT + E", "Email", thunderbird .. " -mail")
o.bind("SUPER + SHIFT + ALT + E", "New email", thunderbird .. " -compose")
o.bind("SUPER + SHIFT + C", "Calendar", thunderbird .. " -calendar")

-- Easy mode: floating windows, an app dock and click-to-focus, for someone who
-- expects macOS. The script owns both halves of the switch (hypr/bin/easy-mode);
-- the same toggle is in the launcher under Appearance, which is the route that does
-- not need a keyboard.
o.bind("SUPER + ALT + E", "Easy mode", os.getenv("HOME") .. "/.config/hypr/bin/easy-mode toggle")

-- The hq queue panel (omarchy/plugins/pneuma.queue), on the monitor with the cursor.
o.bind("SUPER + CTRL + Q", "Queue", "omarchy-shell -q shell toggle pneuma.queue")
-- The queue window (omarchy/plugins/pneuma.queue-window).
o.bind("SUPER + CTRL + SHIFT + Q", "Queue window", "omarchy-shell -q shell toggle pneuma.queue-window")

-- SUPER + right-click opens a menu for the window under the pointer; SUPER +
-- right-drag still resizes. One button doing both needs a drag threshold:
-- at 0 (the default) every press counts as a drag and the click bind never
-- fires. SUPER + left-drag to move is left alone -- it has no click half.
hl.config({ binds = { drag_threshold = 8 } })

-- Which window the pointer is over. Hyprland has no "window at point" call, so
-- it is a scan: the candidates are the mapped, visible windows whose box holds
-- the cursor, and the winner is the one focused most recently (focus_history_id
-- counts up from 0), which is the one on top of any stack.
local function window_at_cursor()
  local cursor = hl.get_cursor_pos()
  if not cursor then return nil end

  local found, found_rank = nil, nil
  for _, window in ipairs(hl.get_windows()) do
    local at, size = window.at, window.size
    if window.mapped and window.visible and at and size then
      local inside = cursor.x >= at.x and cursor.x <= at.x + size.x
        and cursor.y >= at.y and cursor.y <= at.y + size.y
      local rank = window.focus_history_id or math.huge
      if inside and (found_rank == nil or rank < found_rank) then
        found, found_rank = window, rank
      end
    end
  end

  return found
end

-- The menu is a shell plugin (omarchy/plugins/pneuma.window-menu). It is handed
-- the state its rows need rather than looking it up, so the labels are correct
-- the moment it appears.
local function open_window_menu()
  local window = window_at_cursor()
  if not window then return end

  local cursor = hl.get_cursor_pos()
  -- window.group is nil unless the window is stacked, so size 0 stands for
  -- "not in a stack" and the menu has one number to read rather than two.
  local stack = window.group
  local payload = string.format(
    '{"address":"%s","x":%d,"y":%d,"floating":%s,"pinned":%s,"fullscreen":%d,"stackSize":%d,"stackLocked":%s}',
    window.address,
    math.floor(cursor.x),
    math.floor(cursor.y),
    tostring(window.floating == true),
    tostring(window.pinned == true),
    window.fullscreen or 0,
    stack and stack.size or 0,
    tostring(stack ~= nil and stack.locked == true))

  hl.exec_cmd("omarchy-shell pneuma.window-menu open " .. o.shell_quote(payload))
end

-- Omarchy's resize binding is left exactly as it is: `mouse = true` is a held
-- bind and the resize loop needs the button-down it starts from. (Adding `drag`
-- to it made the bind fire once after the threshold with nothing holding the
-- resize open, which stopped it resizing at all.) The menu is a second, separate
-- bind on the same button: `click` fires on a press and release that never
-- travelled past binds.drag_threshold, so a drag stays a resize.
hl.bind("SUPER + mouse:273", open_window_menu, { click = true, description = "Window menu" })

-- Mission Control on a bare SUPER tap (the physical Alt key, which
-- altwin:swap_lalt_lwin turns into SUPER -- see input.lua). On release, so a
-- SUPER combo does not toggle the overview on the way out of the shortcut;
-- the swipe gestures and Escape close it just the same.
hl.bind("SUPER + Super_L", function() hl.exec_cmd("omarchy-shell -q pneuma.overview toggle") end, { release = true })

-- Swap windows in matching workspace slots so each monitor keeps its own block.
hl.unbind("SUPER + SHIFT + ALT + LEFT")  -- was: Move workspace to left monitor
hl.unbind("SUPER + SHIFT + ALT + RIGHT") -- was: Move workspace to right monitor
hl.unbind("SUPER + SHIFT + ALT + UP")    -- was: Move workspace to up monitor
hl.unbind("SUPER + SHIFT + ALT + DOWN")  -- was: Move workspace to down monitor

local function swap_workspace_with_monitor(direction)
  return function()
    local workspace = hl.get_active_workspace()
    local source = hl.get_active_monitor()
    local target = hl.get_monitor(direction)
    if not workspace or workspace.special or workspace.id < 1 or not source or not target
      or target.name == source.name then
      return
    end

    local from = workspace.id
    local to = o.workspaces.workspace_id(target, (from - 1) % o.workspaces.slots + 1)
    if to == from then
      hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(from), monitor = target.name }))
      o.workspaces.reconcile()
      return
    end

    local focused = hl.get_active_window()
    local outgoing = hl.get_workspace_windows(tostring(from))
    local destination = hl.get_workspace(to)
    local incoming = destination and hl.get_workspace_windows(tostring(to)) or {}

    if destination and destination.monitor and destination.monitor.name ~= target.name then
      hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(to), monitor = target.name }))
      destination = hl.get_workspace(to)
    end

    if destination then
      target:set_workspace({ workspace = destination.name })
    else
      hl.dispatch(hl.dsp.focus({ monitor = target.name }))
      hl.dispatch(hl.dsp.focus({ workspace = tostring(to) }))
    end

    for _, window in ipairs(outgoing) do
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(to), follow = false, window = "address:" .. window.address }))
    end
    for _, window in ipairs(incoming) do
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(from), follow = false, window = "address:" .. window.address }))
    end

    if focused then
      for _, window in ipairs(outgoing) do
        if window.address == focused.address then
          hl.dispatch(hl.dsp.focus({ window = "address:" .. focused.address }))
          return
        end
      end
    end
    hl.dispatch(hl.dsp.focus({ monitor = target.name }))
  end
end

o.bind("SUPER + SHIFT + ALT + LEFT", "Swap workspace with left monitor", swap_workspace_with_monitor("l"))
o.bind("SUPER + SHIFT + ALT + RIGHT", "Swap workspace with right monitor", swap_workspace_with_monitor("r"))
o.bind("SUPER + SHIFT + ALT + UP", "Swap workspace with up monitor", swap_workspace_with_monitor("u"))
o.bind("SUPER + SHIFT + ALT + DOWN", "Swap workspace with down monitor", swap_workspace_with_monitor("d"))
