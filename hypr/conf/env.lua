-- Name the cursor theme explicitly: with no theme set (fresh installs have no
-- ~/.icons/default) Hyprland falls back to its built-in cursor and apps disagree
-- on which one to draw. install.sh checks that adwaita-cursors is installed.
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- Qt platform theme. Prefer the KDE one (plasma-integration) so Qt apps like
-- Dolphin repaint live when the shell palette changes; colors come from
-- kdeglobals, style is Breeze. Without its plugin, "kde" silently falls back
-- to stock Qt colors, so use qt6ct instead (palette applies on app start).
local function qt_plugin(name)
	for _, dir in ipairs({
		"/usr/lib/qt6/plugins/platformthemes/",
		"/usr/lib64/qt6/plugins/platformthemes/",
		"/usr/lib/x86_64-linux-gnu/qt6/plugins/platformthemes/",
		"/usr/lib/aarch64-linux-gnu/qt6/plugins/platformthemes/",
	}) do
		local f = io.open(dir .. name, "r")
		if f then
			f:close()
			return true
		end
	end
	return false
end

if not qt_plugin("KDEPlasmaPlatformTheme6.so") and qt_plugin("libqt6ct.so") then
	hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
else
	hl.env("QT_QPA_PLATFORMTHEME", "kde")
end
