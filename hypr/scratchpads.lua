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
-- (pneuma.orchestrator): a floating, pinned zellij session on r2d2 in its own
-- Ghostty instance, shown over whatever workspace is focused. Not a scratchpad
-- in the music sense: no special workspace is ever displayed (that dims the
-- desktop). hypr/bin/agents-dropdown parks the window on special:agents to
-- hide it and moves it back to show it.
o.window("^pneuma\\.agents$", {
  float = true,
  pin = true,
})

hl.unbind("SUPER + A") -- was: Select all
o.bind("SUPER + A", "Agents",
  os.getenv("HOME") .. "/.config/hypr/bin/agents-dropdown toggle")
hl.unbind("SUPER + SHIFT + A") -- was: ChatGPT
o.bind("SUPER + SHIFT + A", "Agent board",
  os.getenv("HOME") .. "/.config/hypr/bin/agents-dropdown board")
