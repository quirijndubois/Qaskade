---
layout: home
title: Requirements
---

# Requirements

## Core

- [Hyprland](https://hyprland.org) - Wayland compositor
- [Quickshell](https://quickshell.outfoxxed.me/) - Custom shell framework (built from git)
- [Kitty](https://sw.kovidgoyal.net/kitty/) - GPU-based terminal emulator
- [Symbols Nerd Font](https://www.nerdfonts.com/) (or any Nerd Font) - icon glyphs used throughout the shell
- JetBrains Mono (`ttf-jetbrains-mono-nerd`) - monospace text
- `adwaita-cursors` - cursor theme
- `papirus-icon-theme` - app launcher and tray icons
- `plasma-integration`, `breeze` and `kconfig` - Qt/KDE apps (Dolphin, …) follow the palette live
- `hyprpolkitagent` (or another polkit agent) - password prompts, e.g. for mounting drives in a file manager
- `python-pillow` - palette extraction from wallpapers (picker, `Alt + R`)
- rsync - used by `install.sh`

`./install.sh` checks all of these and can install missing ones on Arch (`./install.sh --install`).

## Utilities

- [awww](https://github.com/danyspin97/awww) - Wallpaper transitions
- [hypridle](https://github.com/hyprwm/hypridle) - Idle management & sleep
- [hyprshot](https://github.com/Gustash/hyprshot) - Screenshot tool
- NetworkManager (`nmcli`), WirePlumber (`wpctl`), `playerctl`, `brightnessctl` - wifi, volume, media and brightness

## Optional

- [Inter](https://rsms.me/inter/) - preferred UI font (falls back to Noto Sans or the system sans-serif)

- `bluez-utils` - bluetooth page
- `python-evdev` - game controllers (menu navigation, battery, keeping the screen on)
- `sound-theme-freedesktop` - the sound played when the volume changes
- `ffmpeg` - wallpaper thumbnails
- `inotify-tools` - `./install.sh --watch`
- `nautilus` - file manager (`Alt + E`, and the default for opening folders)
- [hyprpicker](https://github.com/hyprwm/hyprpicker) - Color picker
- [wl-clipboard](https://github.com/bugaevc/wl-clipboard) - Clipboard management
- [cliphist](https://github.com/sentriz/cliphist) - Clipboard history
- [pywalfox](https://github.com/Frewacom/pywalfox) - Firefox color sync
- `libpulse` (`pactl`) and `jq` - restoring the audio profile of Bluetooth headphones that reconnect with it off (see [Bar Modules](bar-modules.html))
- `proton-vpn-cli` (`protonvpn`) - the Proton VPN page and bar module (see [Bar Modules](bar-modules.html))
- [wayvnc](https://github.com/any1/wayvnc) and [Sunshine](https://github.com/LizardByte/Sunshine) - remote desktop (see [Remote Access](remote-access.html))
- adw-gtk3 (`adw-gtk-theme`) - live GTK 3 recoloring (see [Theme Engine](theme-engine.html))

---

[← Install Script](install-script.html) • [Keybinds →](keybinds.html)
