---
layout: home
title: Installation
---

# Installation

## 1. Install Dependencies

### Arch Linux

The quickest way is to let the install script do it: `./install.sh --install` (step 2) installs every missing package. To install them by hand:

```bash
# Official repositories
sudo pacman -S hyprland quickshell kitty awww hypridle hyprshot hyprpicker wl-clipboard cliphist \
  networkmanager wireplumber playerctl brightnessctl bluez-utils kconfig rsync python \
  ttf-nerd-fonts-symbols-mono ttf-jetbrains-mono-nerd adwaita-cursors papirus-icon-theme \
  plasma-integration breeze hyprpolkitagent python-pillow
```

> **Do not install dunst.** Quickshell registers itself as the `org.freedesktop.Notifications` D-Bus service. If dunst is running it will claim that name first and Quickshell won't receive any notifications. Mask it:
> ```bash
> systemctl --user mask dunst
> ```

`plasma-integration`, `breeze` and `kconfig` (which provides `kwriteconfig6`) make Qt/KDE apps such as Dolphin follow the palette. Without them those apps keep the stock Qt look.

### Other Distributions

See [Requirements](requirements.html) for the full list of needed packages and what each one does.

---

## 2. Clone and Install

```bash
git clone https://github.com/quirijndubois/Qaskade.git
cd Qaskade
./install.sh
```

This syncs `hypr/`, `kitty/`, and `quickshell/` into `~/.config/`. See [Install Script](install-script.html) for details on what it does and what it skips.

### Watch Mode

Auto-sync on file changes during development:

```bash
./install.sh --watch
```

---

## 3. Firefox Color Sync (Optional)

Install [pywalfox](https://github.com/Frewacom/pywalfox) for live palette updates in Firefox.

```bash
conda create -n pywalfox python=3.11 -y
conda run -n pywalfox pip install pywalfox
conda run -n pywalfox pywalfox install
```

Then install the [Firefox extension](https://addons.mozilla.org/firefox/addon/pywalfox/) and restart Firefox. Palette changes in the settings overlay will update Firefox automatically from that point on.

Wallpaper color extraction (picker, `Alt + R`) doesn't need this environment; it uses the system Python with `python-pillow`, which `./install.sh` checks for.

---

## 4. Wallpapers

Drop images (jpg, png, webp, gif) into `~/wallpapers/`. Subfolders work too, and each folder becomes a tag: `~/wallpapers/nature/forest/pine.jpg` shows up under the `nature` and `forest` categories in the wallpaper picker, in search, and for `Alt + R` when that category is pinned. New images appear the next time you open the picker or the settings overlay.

---

## Next Steps

- [Hyprland Config](hyprland.html) - adjust monitors, programs, and keybinds
- [Hypridle](hypridle.html) - configure idle timeouts
- [Kitty](kitty.html) - understand how terminal theming works
- [Keybinds](keybinds.html) - full keybinding reference

---

[← Overview](index.html) • [Install Script →](install-script.html)
