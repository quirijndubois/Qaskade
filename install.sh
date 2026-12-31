#!/usr/bin/env bash
#
# Qaskade installer.
#
#   ./install.sh               check dependencies, sync configs into ~/.config
#   ./install.sh --watch       same, then re-sync on every change (inotifywait)
#   ./install.sh --install     also install missing packages (Arch: pacman + AUR helper)
#   ./install.sh --yes         don't ask before installing packages
#   ./install.sh --skip-deps   skip the dependency check entirely
#
# Safe to re-run: user-specific files (main-items, user-settings.lua) are never
# overwritten, and the first-run defaults only fill in what isn't set yet.

set -u

cd "$(dirname "$(readlink -f "$0")")" || exit 1

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
WATCH_MODE=0
INSTALL_DEPS=0
ASSUME_YES=0
SKIP_DEPS=0

for arg in "$@"; do
  case "$arg" in
    --watch)     WATCH_MODE=1 ;;
    --install)   INSTALL_DEPS=1 ;;
    -y|--yes)    ASSUME_YES=1 ;;
    --skip-deps) SKIP_DEPS=1 ;;
    -h|--help)   sed -n '3,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg (see --help)" >&2; exit 1 ;;
  esac
done

if [ -t 1 ]; then
  B=$'\e[1m'; R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; D=$'\e[2m'; N=$'\e[0m'
else
  B=; R=; G=; Y=; D=; N=
fi
info() { printf '%s==>%s %s\n' "$B" "$N" "$*"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
bad()  { printf '  %s✗%s %s\n' "$R" "$N" "$*"; }

if [ "$(id -u)" -eq 0 ]; then
  echo "Don't run install.sh as root; it installs into your own ~/.config." >&2
  exit 1
fi

if ! command -v rsync >/dev/null 2>&1; then
  echo "rsync is required (Arch: sudo pacman -S rsync)." >&2
  exit 1
fi

# ── Dependency check ──────────────────────────────────────────────────────────
#
# Each entry: kind|probe|arch-package|level|what it is for
#   kind   cmd  = executable on PATH
#          font = fontconfig family (substring match)
#          py   = python3 module
#          path = file or directory (globs allowed; space-separated
#                 alternatives, any of them counts)
#   level  req  = the shell is broken without it
#          opt  = a feature degrades or is missing without it

DEPS=(
  "cmd|Hyprland|hyprland|req|compositor"
  "cmd|qs|quickshell|req|the shell itself"
  "cmd|kitty|kitty|req|terminal"
  "cmd|python3|python|req|app launcher, theme sync scripts"
  "py|evdev|python-evdev|opt|game controllers: menu navigation, battery"
  "py|PIL|python-pillow|req|palette from wallpaper (picker, Alt+R)"
  "cmd|awww|awww|req|wallpapers"
  "cmd|awww-daemon|awww|req|wallpapers"
  "cmd|hypridle|hypridle|req|idle lock / suspend"
  "cmd|wl-paste|wl-clipboard|req|clipboard"
  "cmd|cliphist|cliphist|req|clipboard history"
  "cmd|hyprshot|hyprshot|req|screenshots"
  "cmd|nmcli|networkmanager|req|wifi page and bar module"
  "cmd|wpctl|wireplumber|req|volume"
  "cmd|playerctl|playerctl|req|media controls"
  "cmd|brightnessctl|brightnessctl|req|brightness keys / OSD"
  "cmd|dbus-send|dbus|req|Qt live recoloring"
  "cmd|gsettings|glib2|req|GTK settings sync"
  "font|Nerd Font|ttf-nerd-fonts-symbols-mono|req|icon glyphs in the bar and overlay"
  "font|JetBrains|ttf-jetbrains-mono-nerd|req|monospace text"
  "path|/usr/share/icons/Adwaita/cursors|adwaita-cursors|req|cursor theme (no theme = invisible/flickering cursor)"
  "path|/usr/share/icons/Papirus|papirus-icon-theme|req|app and tray icons"
  "path|/usr/lib/hyprpolkitagent/hyprpolkitagent /usr/lib/polkit-kde-authentication-agent-1 /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1|hyprpolkitagent|req|password prompts (mounting drives in a file manager)"
  "cmd|kwriteconfig6|kconfig|req|Qt/KDE app colors (Dolphin, …)"
  "path|/usr/lib/qt6/plugins/platformthemes/KDEPlasmaPlatformTheme6.so|plasma-integration|req|Qt/KDE apps follow the palette live"
  "path|/usr/lib/qt6/plugins/styles/breeze6.so|breeze|req|Qt widget style that follows the palette"
  "cmd|bluetoothctl|bluez-utils|opt|bluetooth page"
  "path|/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga|sound-theme-freedesktop|opt|volume change sound"
  "path|/usr/share/themes/adw-gtk3*|adw-gtk-theme|opt|live GTK 3 recoloring"
  "font|Inter|inter-font|opt|preferred UI font"
  "cmd|nautilus|nautilus|opt|file manager (Alt+E)"
  "cmd|hyprpicker|hyprpicker|opt|color picker"
  "cmd|ffmpeg|ffmpeg|opt|wallpaper thumbnails"
  "cmd|inotifywait|inotify-tools|opt|./install.sh --watch"
  "cmd|zsh|zsh|opt|terminal opened at login"
  "cmd|hyfetch|hyfetch|opt|terminal opened at login"
)

FONT_LIST=""
have() {
  case "$1" in
    cmd)  command -v "$2" >/dev/null 2>&1 ;;
    font)
      [ -n "$FONT_LIST" ] || FONT_LIST=$(fc-list : family 2>/dev/null)
      printf '%s\n' "$FONT_LIST" | grep -qiF -- "$2" ;;
    py)   python3 -c "import $2" 2>/dev/null ;;
    path) # space-separated alternatives; any match counts
      local g
      for g in $2; do compgen -G "$g" >/dev/null && return 0; done
      return 1 ;;
  esac
}

MISSING_REQ=()
MISSING_PKGS=()

check_deps() {
  info "Checking dependencies"
  if ! command -v fc-list >/dev/null 2>&1; then
    warn "fc-list not found (fontconfig); font checks will fail"
  fi

  local entry kind probe pkg level why
  for entry in "${DEPS[@]}"; do
    IFS='|' read -r kind probe pkg level why <<<"$entry"
    if have "$kind" "$probe"; then
      continue
    fi
    # Don't list a package twice (awww + awww-daemon)
    case " ${MISSING_PKGS[*]-} " in *" $pkg "*) continue ;; esac
    MISSING_PKGS+=("$pkg")
    if [ "$level" = req ]; then
      MISSING_REQ+=("$pkg")
      bad "$pkg ${D}— $why${N}"
    else
      warn "$pkg ${D}(optional) — $why${N}"
    fi
  done

  # Firefox color sync runs pywalfox from a conda env
  if [ ! -x "$HOME/.conda/envs/pywalfox/bin/pywalfox" ]; then
    warn "pywalfox conda env ${D}(optional) — Firefox color sync; see docs/installation.md${N}"
  fi

  # Another notification daemon would steal org.freedesktop.Notifications
  local d
  for d in dunst mako swaync; do
    if command -v "$d" >/dev/null 2>&1; then
      warn "$d is installed and may claim notifications before Quickshell (systemctl --user mask $d)"
    fi
  done

  if [ ${#MISSING_PKGS[@]} -eq 0 ]; then
    ok "everything is installed"
  fi
}

install_deps() {
  [ ${#MISSING_PKGS[@]} -gt 0 ] || return 0

  if ! command -v pacman >/dev/null 2>&1; then
    warn "Not an Arch system; install the packages above with your package manager."
    return 0
  fi

  if [ "$INSTALL_DEPS" -eq 0 ]; then
    if [ "$ASSUME_YES" -eq 0 ] && [ -t 0 ]; then
      printf '\nInstall the missing packages now? [Y/n] '
      read -r reply
      case "$reply" in [nN]*) return 0 ;; esac
    else
      echo
      echo "Install them with: ./install.sh --install"
      return 0
    fi
  fi

  # Split into repo packages and ones that need the AUR
  local repo=() aur=() p
  for p in "${MISSING_PKGS[@]}"; do
    if pacman -Si "$p" >/dev/null 2>&1; then repo+=("$p"); else aur+=("$p"); fi
  done

  local noconfirm=()
  [ "$ASSUME_YES" -eq 1 ] && noconfirm=(--noconfirm)

  if [ ${#repo[@]} -gt 0 ]; then
    info "Installing: ${repo[*]}"
    sudo pacman -S --needed "${noconfirm[@]}" "${repo[@]}" || warn "pacman failed"
  fi
  if [ ${#aur[@]} -gt 0 ]; then
    local helper=""
    for h in paru yay; do command -v "$h" >/dev/null 2>&1 && { helper=$h; break; }; done
    if [ -n "$helper" ]; then
      info "Installing from the AUR with $helper: ${aur[*]}"
      "$helper" -S --needed "${noconfirm[@]}" "${aur[@]}" || warn "$helper failed"
    else
      warn "Not in the repos and no AUR helper (paru/yay) found: ${aur[*]}"
    fi
  fi

  # Re-check so the summary reflects what actually got installed
  MISSING_REQ=(); MISSING_PKGS=(); FONT_LIST=""
  command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1
  check_deps
}

# ── Sync ──────────────────────────────────────────────────────────────────────

sync_dir() {
  src="$1"
  dest="$CONFIG_DIR/$1"
  mkdir -p "$dest"

  # Exclude the user-specific files
  changes=$(rsync -a --itemize-changes --exclude=main-items --exclude=user-settings.lua \
    --exclude=__pycache__ "$src/" "$dest/" | awk '/^[><]f/ { print $2 }')

  if [ -n "$changes" ]; then
    echo "$changes" | while read -r file; do
      echo "$file has been modified!"
    done
    return 0
  else
    return 1
  fi
}

sync_all() {
  changed=0

  for dir in hypr kitty quickshell; do
    if sync_dir "$dir"; then
      changed=1
      # Hyprland only watches hyprland.lua, not the conf/*.lua files it dofile()s
      if [ "$dir" = "hypr" ] && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        hyprctl reload >/dev/null && echo "Hyprland reloaded!"
      fi
    fi
  done

  if [ "$changed" -eq 0 ]; then
    echo "No files changed!"
  fi
}

# ── First-run defaults (never overwrite existing choices) ─────────────────────

bootstrap() {
  info "First-run defaults"

  # Default settings-menu order
  local qs_conf="$CONFIG_DIR/quickshell"
  if [ ! -f "$qs_conf/main-items" ]; then
    printf 'appearance apps bluetooth wifi clipboard notifications emoji system power\n' > "$qs_conf/main-items"
    ok "created main-items"
  fi

  if [ ! -d "$HOME/wallpapers" ]; then
    mkdir -p "$HOME/wallpapers"
    ok "created ~/wallpapers (drop images here)"
  fi

  # Default cursor theme for apps that don't read XCURSOR_THEME (XWayland, some
  # toolkits look up the "default" theme).
  local user_default="$HOME/.local/share/icons/default/index.theme"
  if [ ! -f "$HOME/.icons/default/index.theme" ] && [ ! -f "$user_default" ] &&
     ! grep -qs '^Inherits=' /usr/share/icons/default/index.theme; then
    mkdir -p "$(dirname "$user_default")"
    printf '[Icon Theme]\nInherits=Adwaita\n' > "$user_default"
    ok "set default cursor theme to Adwaita"
  fi

  # Nautilus opens folders (xdg-open, "show in folder" from other apps)
  if command -v nautilus >/dev/null 2>&1 && command -v xdg-mime >/dev/null 2>&1 &&
     [ -z "$(xdg-mime query default inode/directory 2>/dev/null)" ]; then
    xdg-mime default org.gnome.Nautilus.desktop inode/directory && ok "default file manager set to Nautilus"
  fi

  # GTK cursor + icon theme
  if command -v gsettings >/dev/null 2>&1; then
    local schema=org.gnome.desktop.interface
    if gsettings get "$schema" cursor-theme >/dev/null 2>&1; then
      local icons
      icons=$(gsettings get "$schema" icon-theme 2>/dev/null)
      if [ "$icons" = "'Adwaita'" ] && [ -d /usr/share/icons/Papirus-Dark ]; then
        gsettings set "$schema" icon-theme 'Papirus-Dark' 2>/dev/null && ok "GTK icon theme set to Papirus-Dark"
      fi
    fi
  fi

  # Qt/Quickshell icon theme (app launcher, tray) comes from kdeglobals
  if command -v kwriteconfig6 >/dev/null 2>&1 && command -v kreadconfig6 >/dev/null 2>&1; then
    if [ -z "$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null)" ]; then
      local theme=breeze
      [ -d /usr/share/icons/Papirus-Dark ] && theme=Papirus-Dark
      kwriteconfig6 --file kdeglobals --group Icons --key Theme "$theme" && ok "Qt icon theme set to $theme"
    fi
  fi
}

# ── Main ──────────────────────────────────────────────────────────────────────

if [ "$SKIP_DEPS" -eq 0 ]; then
  check_deps
  install_deps
  echo
fi

info "Syncing configs into $CONFIG_DIR"
sync_all
echo
bootstrap
echo

if [ ${#MISSING_REQ[@]} -gt 0 ]; then
  printf '%sInstall complete, but required packages are missing:%s %s\n' "$Y" "$N" "${MISSING_REQ[*]}"
else
  printf '%sInstall complete%s\n' "$G" "$N"
fi
if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
  echo "Log into Hyprland (start-hyprland, or pick it in your display manager) to use Qaskade."
fi

# Watch mode
if [ "$WATCH_MODE" -eq 1 ]; then
  if ! command -v inotifywait >/dev/null 2>&1; then
    echo "--watch needs inotifywait (Arch: sudo pacman -S inotify-tools)." >&2
    exit 1
  fi
  echo "Watching for changes..."
  inotifywait -m -r -e modify,create,delete,move \
    hypr kitty quickshell |
  while read -r _; do
    sync_all
  done
fi
