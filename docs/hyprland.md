---
layout: home
title: Hyprland Config
---

# Hyprland Config

Qaskade uses a modern Lua-based Hyprland config (`hypr/hyprland.lua`) instead of the traditional INI format. The `hl` global provides the full Hyprland API.

---

## User Guide

### Monitors

The config ships with a two-monitor setup. Edit `hyprland.lua` to match your outputs:

```lua
hl.monitor({ output = "DP-2",    mode = "1920x1080", position = "0x0",    scale = 1 })
hl.monitor({ output = "HDMI-A-1", mode = "2560x1080", position = "1920x0", scale = 1 })
```

Workspaces 1-5 default to `DP-2`, workspaces 6-9 to `HDMI-A-1`. You can also change this live from **Settings → Settings → Arrangement & workspaces**.

### Laptop Lid

Closing the lid while an external monitor is connected turns the laptop panel off, and opening it turns the panel back on. Without an external monitor the lid is left to logind (usually suspend).

### Programs

Three variables at the top control which apps keybinds launch:

```lua
local terminal    = 'kitty --directory "$HOME"'
local fileManager = "nautilus --new-window"
local browser     = "firefox"
```

Apps inherit Hyprland's working directory, which is wherever Hyprland was started from (for example the repo, if you start it from the shell you ran `install.sh` in). So the terminals pass `--directory "$HOME"`, and `autostart.lua` starts Quickshell with `cd "$HOME"`, which covers everything it launches (app launcher, tray).

### Autostart

Programs started on login:

| Program | Purpose |
|---|---|
| `kitty` | Terminal with hyfetch on launch |
| `quickshell` | The Qaskade shell itself |
| polkit agent | Password prompts for mounting drives etc.; the first of hyprpolkitagent, polkit-kde or polkit-gnome that is installed |
| `solaar --window=hide` | Logitech peripheral manager (hidden) |
| `librepods --hide` | AirPods manager (hidden); the bar reads per-pod battery from it |
| `hypridle` | Idle/sleep management |
| `awww-daemon` | Wallpaper transition daemon |
| `wl-paste --watch cliphist store` | Clipboard history collection |
| `wayvnc 127.0.0.1 5900` | VNC server, localhost only (see [Remote Access](remote-access.html)) |
| `sunshine ~/.config/hypr/sunshine.conf` | Moonlight streaming host (see [Remote Access](remote-access.html)) |

### Appearance

| Setting | Value | Notes |
|---|---|---|
| `gaps_in` | 5px | Gap between windows |
| `gaps_out` | 10px | Gap between windows and screen edge |
| `border_size` | 0 | Borders disabled |
| `rounding` | 10px | Window corner radius |
| `blur` | enabled, 5px, 3 passes | Compositor blur |
| `shadow` | enabled, range 4 | Subtle window shadows |
| `layout` | dwindle | Default tiling layout |

### Window Rules

Client maximize requests are ignored, and a window inhibits idle only while it is fullscreen:

```lua
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ match = { class = ".*" }, idle_inhibit = "fullscreen" })
```

Games open on the first empty workspace, while every other app opens on the current one. All windows of one game (launcher, splash screen, the game itself) end up on the same workspace. This is a `window.open` hook in `hypr/conf/rules.lua` rather than a static rule, because it has to look at the windows that are already open:

- The window's process environment (`/proc/<pid>/environ`) decides which game it belongs to: `SteamGameId`/`SteamAppId` (anything Steam launched, including Proton and gamescope), then `WINEPREFIX` (Lutris, Heroic, plain Wine). As a fallback, a window counts as a game when its initial class is `steam_app_<id>`, `gamescope` or ends in `.exe`, or when it reports the `game` content type.
- If another window with the same key is open, the new window moves to that window's workspace. Otherwise it moves to the first empty workspace, unless it is already alone on its own.

The launchers themselves (Steam, Lutris, Heroic) don't match and stay put. Non-game Wine apps are treated as games too, and all apps in one Wine prefix share a workspace.

The settings overlay needs no rule - it is part of the bar's layer surface, not a window.

### Input

- **Mouse sensitivity** - `0.4` (adjustable live from Settings)
- **PlayStation controller touchpad** - its own pointer speed, `-0.2` (in `input.lua`, not affected by the one in Settings)
- **Natural scroll** - enabled on touchpad (mouse and touchpad adjustable separately from Settings)
- **Scroll factor** - `0.4` on touchpad (mouse and touchpad adjustable separately from Settings)
- **3-finger swipe** - horizontal swipe switches workspaces
- **Mouse drag** - `Alt + LMB` to drag windows, `Alt + RMB` or `Alt + Ctrl + LMB` to resize

### Cursor Zoom

`Alt + =` and `Alt + -` zoom the cursor in steps of 0.25 between 1.0 and 3.0. `Alt + 0` resets to 1.0. Zoom is handled in Lua:

```lua
local function zoom(offset)
    local current = hl.get_config("cursor.zoom_factor") or 1.0
    current = math.max(MIN_ZOOM, math.min(MAX_ZOOM, current + offset))
    hl.config({ cursor = { zoom_factor = current } })
end
```

### Multimedia Keys

Volume, brightness, mic, and media playback keys all work out of the box. Media keys use `wpctl` for volume and `playerctl` for playback.

### Logitech MX Special Keys

Logitech's MX keyboards (MX Mechanical Mini, MX Keys S/Mini) send Windows shortcuts for their special keys instead of keysyms. `keybindings.lua` binds each chord, plus the keysym other keyboards send for the same function:

| Key | Sends | Action |
|-----|-------|--------|
| Emoji (F7) | `Super + Ctrl + Alt + Shift + Space` (also `Super + .`, `XF86EmojiPicker`) | Emoji picker |
| Screenshot (F8) | `Super + Shift + S` (also `Print`) | `hyprshot -m region` |
| Mic mute (F9) | `F13` (also `XF86AudioMicMute`) | Toggle the default source's mute |
| Search (F10) | `Super + S` (also `XF86Search`) | Search |
| Lock (Fn + Del) | `Super + L` (also `XF86ScreenSaver`) | Lock screen |

Play/pause, mute and volume are normal media keys. Easy-Switch (F1–F3), backlight (F4/F5) and the backlight effect (Fn + Vol−) are handled by the keyboard and send nothing. Dictation (F6, `Super + H`) is unbound. Because `mainMod` is Alt, the Super chords don't clash with other binds, and typing them by hand does the same thing.

---

## Internals

**File:** `hypr/hyprland.lua`

### Lua API

Hyprland's Lua config replaces the traditional `.conf` format. The `hl` global exposes:

- `hl.monitor(...)` - configure outputs
- `hl.workspace_rule(...)` - assign workspaces to monitors
- `hl.config({ ... })` - set nested config values
- `hl.curve(name, { ... })` - define bezier curves
- `hl.animation({ ... })` - configure animation properties
- `hl.bind(key, action, opts)` - register keybindings
- `hl.gesture({ ... })` - register touchpad gestures
- `hl.env(key, value)` - set environment variables
- `hl.on(event, fn)` - event callbacks (e.g. `hyprland.start`)
- `hl.window_rule({ ... })` - add window rules
- `hl.get_config(path)` - read a config value at runtime

### Animation Curves

5 custom bezier curves are defined:

| Name | Points | Character |
|---|---|---|
| `easeOutQuint` | `(0.23,1), (0.32,1)` | Fast decelerate, smooth stop |
| `easeInOutCubic` | `(0.65,0.05), (0.36,1)` | Slow start and end |
| `linear` | `(0,0), (1,1)` | Constant speed |
| `almostLinear` | `(0.5,0.5), (0.75,1)` | Near-linear with slight ease-out |
| `quick` | `(0.15,0), (0.1,1)` | Instant start, smooth stop |

These are applied across windows, layers, and workspace transitions. Windows use `easeOutQuint` for a snappy feel; workspaces and fades use `almostLinear` for a smoother feel.

### User Settings Override

The last lines of `hyprland.lua` load `user-settings.lua` if it exists:

```lua
local _us = os.getenv("HOME") .. "/.config/hypr/user-settings.lua"
local _f = io.open(_us, "r")
if _f then _f:close(); dofile(_us) end
```

This file is excluded from `install.sh` syncing and git tracking, making it the right place for machine-specific overrides (different monitors, peripherals, sensitivity). The System page of the settings overlay generates it, so changes made there persist across reloads and reinstalls; manual edits to it are overwritten the next time a system setting is changed.

### Lid Switch and Monitor Safety Net

**Files:** `hypr/conf/lid.lua`, `quickshell/scripts/monitor-guard.sh`

`lid.lua` is loaded after `user-settings.lua`. When `/proc/acpi/button/lid/*/state` reads `closed` and a non-internal connector under `/sys/class/drm/card*-*/status` is `connected`, it adds `hl.monitor({ output = <panel>, disabled = true })` for every connected internal panel (`eDP*`, `LVDS*`, `DSI*`), overriding the panel's rule from `user-settings.lua`. It also binds `switch:on:Lid Switch` and `switch:off:Lid Switch` (locked, so they work on the lock screen) to `hyprctl reload`, which re-runs the check. Because the lid state lives only in this file, opening the lid restores whatever `user-settings.lua` says about the panel.

`lid.lua` also guards startup and every reload: it reads the `disabled = true` lines from `user-settings.lua`, adds the panels it turned off for the lid, and if that would leave every connected output disabled (for example the laptop panel was disabled while docked and the session now starts undocked), it adds an enabling rule (`mode = "preferred"`, `position = "auto"`, `scale = 1`) for each connected output. `monitor-guard.sh` can't cover this case, because it only runs when the screen set changes inside a running session.

The settings overlay doesn't save a panel that is off only because of the lid as disabled. A monitor Hyprland reports as disabled whose `user-settings.lua` line has no `disabled = true` keeps that line unchanged when the file is regenerated.

`shell.qml` runs `monitor-guard.sh` one second after the screen set changes. When no output is active any more (an external monitor was unplugged while the laptop panel was disabled), it removes `disabled = true` from `user-settings.lua` and reloads. When the lid is closed and the internal panel is active next to another monitor (one was plugged in with the lid shut), it reloads so `lid.lua` turns the panel off. Turning a monitor off on purpose also changes the screen set, but neither condition matches it, so the guard leaves it alone.

### Environment Variables

| Variable | Value | Purpose |
|---|---|---|
| `XCURSOR_THEME` | Adwaita | Cursor theme (from `adwaita-cursors`) |
| `XCURSOR_SIZE` | 24 | X11 cursor size |
| `HYPRCURSOR_SIZE` | 24 | Hyprland cursor size |
| `QT_QPA_PLATFORMTHEME` | kde (qt6ct if `plasma-integration` is missing) | Qt theming; see [Theme Engine](theme-engine.html) |

### Cursor

`input.lua` sets `cursor.no_hardware_cursors = 1`, so Hyprland draws the pointer in software. With hardware cursors, some GPUs and drivers (NVIDIA, virtual machines, some AMD and Intel setups) only show the pointer while it moves, and it disappears as soon as it stops. On a machine where hardware cursors work, add `hl.config({ cursor = { no_hardware_cursors = 2 } })` to `user-settings.lua` to switch back to Hyprland's automatic choice.

---

[← Keybinds](keybinds.html) • [Hypridle →](hypridle.html)
