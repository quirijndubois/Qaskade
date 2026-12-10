-- See https://wiki.hypr.land/Configuring/Basics/Autostart/
hl.on("hyprland.start", function()
	-- Apps started through D-Bus/systemd (Dolphin, portals, …) don't inherit
	-- Hyprland's env; push the theming variables to them as well.
	hl.exec_cmd("dbus-update-activation-environment --systemd QT_QPA_PLATFORMTHEME XCURSOR_THEME XCURSOR_SIZE WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
	hl.exec_cmd('kitty -e zsh -c "sleep 1 && hyfetch; exec zsh"')
	-- hl.exec_cmd("waybar")
	hl.exec_cmd("quickshell")
	hl.exec_cmd("solaar --window=hide")
	-- AirPods battery for the bar; quickshell reads it from its tray tooltip
	hl.exec_cmd("librepods --hide")
	hl.exec_cmd("hypridle")
	hl.exec_cmd("awww-daemon")
	hl.exec_cmd("wl-paste --watch cliphist store")
	-- Remote desktop: VNC on localhost only (reached through the SSH tunnel),
	-- and Sunshine for Moonlight streaming (reached over WireGuard)
	hl.exec_cmd("wayvnc 127.0.0.1 5900")
	hl.exec_cmd("sunshine $HOME/.config/hypr/sunshine.conf")
	hl.exec_cmd("hyprctl dispatch workspace 1")
end)
