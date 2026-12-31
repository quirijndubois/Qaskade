-- Ignore client maximize requests (kitty opens maximized since Hyprland 0.56)
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })

-- Keep the screen on while any window is fullscreen
hl.window_rule({ match = { class = ".*" }, idle_inhibit = "fullscreen" })

-- Steam's on-screen keyboard can only type into X11 apps, so Qaskade's opens in
-- its place. Unseen and unfocused for the moment until it's closed.
local steamKeyboard = "Steam Input On-screen Keyboard"
hl.window_rule({ match = { class = "steam", title = steamKeyboard }, no_focus = true, no_anim = true, opacity = 0 })
hl.on("window.open", function(w)
	if w.class == "steam" and w.title == steamKeyboard then
		hl.dispatch(hl.dsp.window.close({ window = w }))
		hl.dispatch(hl.dsp.exec_cmd("quickshell ipc -c default call keyboard openForSteam"))
	end
end)

-- Games open on the first empty workspace; normal apps open where you are.
-- Every window of one game (launcher, splash, game) shares that workspace,
-- grouped by the Steam game id or Wine prefix the process was started with.
local function readEnv(pid)
	local f = pid and pid > 0 and io.open("/proc/" .. pid .. "/environ", "rb")
	if not f then
		return {}
	end
	local data = f:read("a") or ""
	f:close()
	local env, pos = {}, 1
	while pos <= #data do
		local stop = data:find("\0", pos, true) or #data + 1
		local entry = data:sub(pos, stop - 1)
		local eq = entry:find("=", 1, true)
		if eq then
			env[entry:sub(1, eq - 1)] = entry:sub(eq + 1)
		end
		pos = stop + 1
	end
	return env
end

local function gameKey(w)
	local env = readEnv(w.pid)
	local steamId = env.SteamGameId or env.SteamAppId
	if steamId and steamId ~= "" and steamId ~= "0" then
		return "steam:" .. steamId
	end
	if env.WINEPREFIX then
		return "wine:" .. env.WINEPREFIX
	end
	local class = w.initial_class or ""
	if class:match("^steam_app_%d+$") or class == "gamescope" or class:match("%.exe$") or w.content_type == "game" then
		return "class:" .. class
	end
end

-- address -> game key (false for normal apps), so /proc is read once per window
local gameKeys = {}
local function keyOf(w)
	if gameKeys[w.address] == nil then
		gameKeys[w.address] = gameKey(w) or false
	end
	return gameKeys[w.address]
end

hl.on("window.open", function(w)
	local key = keyOf(w)
	if not key or not w.workspace or w.workspace.special then
		return
	end
	for _, other in ipairs(hl.get_windows()) do
		local ws = other.workspace
		if other.address ~= w.address and ws and not ws.special and keyOf(other) == key then
			if ws.id ~= w.workspace.id then
				hl.dispatch(hl.dsp.window.move({ window = w, workspace = ws.id }))
			end
			return
		end
	end
	-- First window of this game; already alone if it was launched on an empty workspace
	if w.workspace.windows > 1 then
		hl.dispatch(hl.dsp.window.move({ window = w, workspace = "empty" }))
	end
end)

hl.on("window.destroy", function(w)
	if w then
		gameKeys[w.address] = nil
	end
end)
