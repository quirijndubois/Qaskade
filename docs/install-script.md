---
layout: home
title: Install Script
---

# Install Script

`install.sh` checks that everything Qaskade needs is installed, syncs the repo's config directories into `~/.config/` using `rsync`, and fills in first-run defaults. It can optionally watch for changes.

---

## User Guide

### Basic Install

```bash
./install.sh
```

1. Checks dependencies: programs, Python modules (Pillow), fonts, icon and cursor themes, and the optional pywalfox conda environment for Firefox sync. Missing required packages are marked `✗`, optional ones `!`. It also warns when another notification daemon (dunst, mako, swaync) is installed.
2. On Arch, offers to install the missing packages (repo packages through `pacman`, the rest through `paru` or `yay`).
3. Copies `hypr/`, `kitty/`, and `quickshell/` into `~/.config/hypr/`, `~/.config/kitty/`, and `~/.config/quickshell/`. Prints which files changed.
4. Applies first-run defaults (see below).

The script refuses to run as root, and works from any directory.

### Options

| Option | Effect |
|---|---|
| `--watch` | Re-sync on every change after the initial install |
| `--install` | Install missing packages without asking |
| `--yes` | Pass `--noconfirm` to pacman / the AUR helper and skip the prompt |
| `--skip-deps` | Skip the dependency check |

Without `--install`, the script asks before installing when it runs in a terminal, and only prints the missing packages otherwise.

### Watch Mode

```bash
./install.sh --watch
```

After the initial sync, watches all three source directories for file changes using `inotifywait` and re-syncs automatically. Useful while editing configs.

### What Gets Skipped

Two paths are excluded from syncing:

- `main-items` - your personal settings menu order
- `user-settings.lua` - your machine-specific Hyprland overrides

These live in `~/.config/quickshell/` and `~/.config/hypr/` and are never overwritten by the install script.

---

## Internals

**File:** `install.sh`

### Sync with rsync

Each directory is synced with:

```sh
rsync -a --itemize-changes \
    --exclude=main-items \
    --exclude=user-settings.lua \
    "$src/" "$dest/"
```

`--itemize-changes` gives per-file output in the format `>f...` for changed files and `<f...` for received files. The script filters this with `awk '/^[><]f/ { print $2 }'` to extract just the filenames and prints them.

If anything under `hypr/` changed and Hyprland is running (`$HYPRLAND_INSTANCE_SIGNATURE` is set), the script runs `hyprctl reload`. Hyprland's auto-reload only watches `hyprland.lua` itself, so edits to the `conf/*.lua` files it `dofile`s would otherwise not take effect until the next login.

### Dependency Check

The `DEPS` array lists every dependency as `kind|probe|arch-package|level|purpose`. `kind` is `cmd` (an executable on `PATH`), `py` (a module `python3` can import), `font` (a substring of a `fc-list : family` entry) or `path` (a file or glob). `level` is `req` or `opt`. Missing packages are collected once each. With `--install`, or after a yes at the prompt, each one goes to `pacman -S --needed` if `pacman -Si` finds it, and to `paru`/`yay` otherwise. After installing, the font cache is refreshed and the check runs again so the final summary is accurate.

### First-Run Defaults

`bootstrap()` only fills in what isn't set yet, so re-running never overrides a choice you made:

- `~/.config/quickshell/main-items` gets the default menu order (`appearance apps bluetooth wifi clipboard notifications emoji system power`).
- `~/wallpapers/` is created.
- If no `default` cursor theme exists (in `~/.icons`, `~/.local/share/icons` or `/usr/share/icons`), `~/.local/share/icons/default/index.theme` is written to inherit Adwaita. XWayland and some toolkits look the cursor up there rather than through `XCURSOR_THEME`.
- If Nautilus is installed and no app is the default for folders (`inode/directory`), Nautilus is made the default, so `xdg-open` on a folder and "show in folder" from other apps open it.
- If the GTK icon theme is still the stock `Adwaita` and Papirus is installed, it is set to `Papirus-Dark`.
- If `kdeglobals` has no icon theme, it is set to `Papirus-Dark` (or `breeze`). Quickshell's app launcher and tray look icons up through the Qt icon theme.

### Watch Mode

`inotifywait` monitors `hypr/`, `kitty/`, and `quickshell/` recursively for `modify`, `create`, `delete`, and `move` events:

```sh
inotifywait -m -r -e modify,create,delete,move hypr kitty quickshell \
    | while read -r _; do
        sync_all
    done
```

Every event triggers a full `sync_all`, which runs `rsync` on all three directories and reports any changed files.

---

[← Installation](installation.html) • [Requirements →](requirements.html)
