-- See https://wiki.hypr.land/Configuring/Basics/Autostart/
hl.on("hyprland.start", function()
	-- Apps started through D-Bus/systemd (Dolphin, portals, …) don't inherit
	-- Hyprland's env; push the theming variables to them as well.
	hl.exec_cmd("dbus-update-activation-environment --systemd QT_QPA_PLATFORMTHEME XCURSOR_THEME XCURSOR_SIZE WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
	hl.exec_cmd('kitty --directory "$HOME" -e zsh -c "sleep 1 && hyfetch; exec zsh"')
	-- hl.exec_cmd("waybar")
	-- From $HOME, so apps it launches (app launcher, tray) don't inherit
	-- Hyprland's working directory.
	hl.exec_cmd('cd "$HOME" && exec quickshell')
	-- Polkit authentication agent: without one, anything that needs a password
	-- (mounting drives in a file manager, GParted, …) fails with "Not
	-- authorized" instead of asking. Hyprland doesn't start one by itself.
	hl.exec_cmd(table.concat({
		"for a in",
		"/usr/lib/hyprpolkitagent/hyprpolkitagent",
		"/usr/libexec/hyprpolkitagent",
		"/usr/lib/polkit-kde-authentication-agent-1",
		"/usr/libexec/polkit-kde-authentication-agent-1",
		"/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1",
		"/usr/libexec/polkit-gnome-authentication-agent-1;",
		'do [ -x "$a" ] && exec "$a"; done',
	}, " "))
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
