-- Nested test compositor for the panel tests (run.sh); QLAPTOP is the headless output they use.
hl.config({
  xwayland = { enabled = false },
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
  ecosystem = { no_update_news = true, no_donation_nag = true },
  decoration = { rounding = 14 },
  general = { gaps_out = 14 },
})
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.25 })
hl.monitor({ output = "QLAPTOP", mode = "1920x1200@60", position = "0x0", scale = 1.25 })
