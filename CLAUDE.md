# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Qaskade is a Hyprland desktop "rice": a Quickshell (QML) shell plus the Hyprland, hypridle and Kitty configs it depends on. There is no build step, test suite or linter. The repo is the source of truth, and `install.sh` rsyncs `hypr/`, `kitty/` and `quickshell/` into `~/.config/`.

The entire shell and hyprland setup must be confined to this project repo. Running install.sh on another one of my machines should replicate the entire rice.

- `./install.sh` does a one-shot sync. `./install.sh --watch` re-syncs on every change (inotifywait), which is how changes are tested live.
- The sync excludes the user-specific files `quickshell/main-items` and `hypr/user-settings.lua`.
- **Only edit files in this repo. Do not copy them into `~/.config/` or run `install.sh`.** The user deploys changes themselves.

Because the code runs from `~/.config`, the QML and scripts reference `$HOME/.config/quickshell/scripts/...` and `$HOME/.config/quickshell/<state-file>` with absolute paths, not paths relative to the repo.

`docs/` is a Jekyll (minima) GitHub Pages site with the user guide and an "Internals" write-up for each feature. Update the matching page when you change behavior it describes.

## Quickshell architecture

- **`quickshell/shell.qml`** is the root `ShellRoot`. It owns global state (`settingsOpen`, `barVisible`, `sessionLocked`, `wallpaperPickerOpen`), instantiates the windows, runs background `Process`es (clipboard watcher, awww-daemon watchdog), and builds the bar per screen through `Variants`. It also exposes every `IpcHandler` target (`settings`, `clipboard`, `lock`, `statusbar`, `keyboard`, `theme`, `osd`, `idle`, `wallpaper`, `vpn`). Hyprland keybinds and the scripts call these with `qs ipc -c default call <target> <fn>`. If you rename or add an IPC function, check `hypr/conf/keybindings.lua` and `quickshell/scripts/` for callers.
- **Singletons** (`pragma Singleton`, registered in `quickshell/qmldir`) are `Theme`, `Notifications`, `OsdState`, `BarHover`, `InhibitState`, `LibrePods`, `GitRepos`, `DockerStatus`, `ClaudeUsage`, `ProtonVpn` and `Controllers`. Each subdirectory (`modules/`, `windows/`) has its own `qmldir`. A new QML type must be registered there.
- **`Theme.qml`** is the central config and state singleton:
  - It holds the palettes. `applyPalette(name)` is a big if-chain over the built-in palettes, each with 11 colors. The colors animate through `Behavior`s, and `_target` holds the final values that are pushed to external apps so they never see animation frames.
  - It holds the design tokens (fonts, type scale, radii, `hairline`/`hover`/`selected`/`track` overlays, `icons` glyph map) and the bar module positions (`showClock`, … each `left`/`center`/`right`/`disabled`). There is one bar design; don't reintroduce design variants.
  - On every palette change it syncs colors out to Kitty (`update-kitty-colors.sh` over Kitty remote-control sockets), Firefox (pywalfox), Hyprland borders, and GTK 3/4 + Qt/KDE via `scripts/sync-system-colors.py`. GTK 3 goes live by alternating between two generated theme names (`Qaskade-A`/`Qaskade-B`); Qt goes live through the KDE platform theme (`QT_QPA_PLATFORMTHEME=kde`) and a `KGlobalSettings` D-Bus signal; libadwaita can only pick up accent and light/dark live.
  - It persists every setting as a small plain-text file under `~/.config/quickshell/` (`theme`, `bar-modules`, `custom-palette`, …). `saveToFile()` writes them and `Process { cat … }` loaders read them back. Follow that pattern for new persistent settings.
- **`windows/SettingsWindow.qml`** (~5k lines) is the keyboard-driven overlay: launcher, clipboard, emoji, notifications, Connections (Wi-Fi, Bluetooth, VPN) and Developer (Git, Docker, Claude usage) as menus of sub-pages, Settings (appearance + system), power, and more. It is a single component switched by `root.page`. When you add a page, add it to each `root.page === "..."` dispatch chain: page-enter loading, Enter/activate, and the `maxIdx` navigation bounds. System settings apply live through `hyprctl` and persist into `~/.config/hypr/user-settings.lua`.
- **`components/`** holds shared UI pieces (`Label`, `Icon`, `ListRow`, `PageHeader`, `Toggle`, `Slider`, `Meter`, …). Build new UI from these instead of raw `Text`/`Rectangle` styling.
- **`modules/`** contains the bar widgets. `BarRow` holds every module for one position, and `shell.qml` places three `Island` notches (left/center/right). Hover popups are `Component`s passed to `BarHover.show(id, comp, x, screen)`; the card sizes itself to the content's `implicitHeight`.
- **The center notch is the only place panels appear.** Settings, the wallpaper picker, the OSD, notifications and the clipboard confirmation are modes of the center `Island` (`panel.centerMode` in `shell.qml`), not separate windows. `SettingsWindow` and `WallpaperPicker` are plain Items instantiated once and reparented into the host monitor's notch. New overlays should become another mode rather than a new window. The exceptions are the lock screen (it needs its own session-lock surface), the on-screen keyboard (`windows/OnScreenKeyboard.qml`, used along with a panel) and the idle countdown (`windows/IdleWarning.qml`), which sits in the middle of the screen so it gets noticed.
- **`scripts/`** holds helpers that QML runs through `Process`:
  - `extract-palette.py` turns a wallpaper into `custom-palette` and then triggers `theme setCustom` over IPC.
  - `wallpaper_index.py` is the only place that lists wallpapers: recursive, keyed by path relative to `~/wallpapers`, the folders a wallpaper sits in are its tags. Use it instead of `ls ~/wallpapers`.
  - `random-wallpaper.sh` sets a random wallpaper with awww.
  - `gen-thumbs.sh` maintains the wallpaper thumbnail cache.
  - `list_apps.py` supplies the app launcher.
  - `librepods-battery.sh` reads per-pod AirPods battery from librepods' tray tooltip (it has no other API) for the `LibrePods` singleton.
  - `bt-audio-guard.sh` runs for the whole session and switches Bluetooth audio cards that connect with profile `off` (as remembered by WirePlumber) to their best profile.
  - `gamepad.py` reads game controllers for the `Controllers` singleton: buttons (while a panel is open, with the controller grabbed), battery, whether one is in use, and chords with PS / Xbox (mapped to Hyprland dispatchers in `shell.qml`'s `padChords`), and types for the on-screen keyboard through a virtual uinput one. Buttons reach the panels through `padKey()`, which calls the keyboard's `handleKey()`, so new keys only need handling there.
  - `bt-unblock.sh` turns Bluetooth on when rfkill blocks it (unblock, then power on); the Bluetooth power toggles run it when the adapter's state is `Blocked`.
  - `tray-appindicators.sh` lists AppIndicator tray items (Steam, Solaar, …), whose left click launches the app's desktop entry to raise its window.
  - `git-status.py` prints the branch, changes and ahead/behind counts of every repo under `~/dev` (`--fetch` fetches first) for the `GitRepos` singleton.
  - `docker-status.py` prints all Docker containers grouped by compose project for the `DockerStatus` singleton (`--stats` prints per-container CPU and memory instead).
  - `claude-usage.py` prints Claude subscription usage limits for the `ClaudeUsage` singleton. It asks the endpoint behind Claude Code's `/usage` with Claude Code's OAuth token and falls back to what Claude Code's status line saved (`--statusline`).
  - `protonvpn-status.py` prints the Proton VPN account and connection (`--countries` adds the country list; `--servers XX` prints one country's servers from the CLI's cached server list) from the `protonvpn` CLI for the `ProtonVpn` singleton. Sign-in, connect and disconnect run the CLI directly from `ProtonVpn.qml`.

## Hyprland config

The Hyprland config is written in **Lua**, not hyprlang. `hypr/hyprland.lua` `dofile`s each file in `hypr/conf/*.lua` (monitors, autostart, env, appearance, layouts, rules, input, keybindings). It then loads the untracked `~/.config/hypr/user-settings.lua` if that file exists. `hypr/hypridle.conf` uses the normal hypridle syntax.
