-- Ignore client maximize requests (kitty opens maximized since Hyprland 0.56)
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })

-- Keep the screen on while any window is fullscreen
hl.window_rule({ match = { class = ".*" }, idle_inhibit = "fullscreen" })
