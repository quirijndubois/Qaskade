---
layout: home
title: Settings Overlay
---

# Settings Overlay

The settings overlay is Qaskade's central control panel - a panel that grows out of the bar's center notch, with fuzzy search across all configuration options.

---

## User Guide

### Opening

`Alt + S` toggles the overlay. The window is also reachable from the menu button (a 2×2 dot grid) if you enable it in **Bar layout**. Rows can be clicked as well as navigated with the keyboard.

### Navigation

- **Type** to fuzzy-search across all items on the current page
- **Arrow keys** to move selection
- **Enter** to activate/select
- **Escape** to close or go back
- **Shift + Up / Down** to reorder main menu items (order is saved)

#### Vim Binds

Enable **Vim keys** under Settings → Settings → Shell to switch to a modal navigation style:

- `h` / `l` - go back / activate item (same as Left / Right)
- `j` / `k` - move selection down / up
- `i` - enter search mode (type to fuzzy-search)
- `Escape` - exit search mode (or close/go back if not in search mode)

The setting is persisted to `~/.config/quickshell/vim-binds`.

#### Game Controllers

PlayStation, Xbox and most other controllers work in the overlay and the wallpaper picker, over Bluetooth or USB:

| Button | Action |
|---|---|
| Press PS / Xbox | Open the menu, or close it |
| D-pad / left stick | Move; hold to repeat |
| ✕ / A | Select |
| ○ / B | Back, or close from the main menu |
| □ △ / X Y | Same as `R`: rescan, refresh, random wallpaper |
| L1 / R1 | Several rows up / down (previous / next category in the wallpaper picker) |
| L2 / R2 | Volume down / up |
| Options / Menu | App launcher |

Hold PS / Xbox and press something else to get around Hyprland, with or without a panel open:

| PS / Xbox + | Action |
|---|---|
| D-pad | Focus the window in that direction |
| Left stick | Move the window in that direction |
| L1 / R1 | Previous / next workspace |
| L2 / R2 | Take the window to the previous / next workspace |
| ✕ / A | App launcher |
| □ / X, or R3 | On-screen keyboard |
| △ / Y | Fullscreen |
| L3 | Float |
| ○ / B, held for 0.6 s | Close the window |

Qaskade's keyboard replaces Steam's, which can only type into X11 apps: `rules.lua` closes that window as it opens and opens Qaskade's instead. Only the one Steam draws inside a game with its overlay stays. Steam has more combinations with the PS / Xbox button while it runs (△ / Y turns the controller off, L1 / R1 click, R2 takes a screenshot, …); unbind them under Steam → Settings → Controller → Guide button chord layout if both react.

The on-screen keyboard stays on top of everything, fullscreen apps included, and types into whatever has the focus: any app, or the overlay's own search and password fields.

| Button | On the keyboard |
|---|---|
| D-pad / left stick, ✕ / A | Move and type (hold to repeat); the mouse works too |
| □ / X, △ / Y | Backspace, space |
| L1 / R1 | Cursor left / right |
| L2 | Shift for one key, again for caps lock, again for off |
| L3 | Letters → numbers → Fn |
| R2 or Options / Menu | Enter |
| Right stick | Move the keyboard around the screen |
| ○ / B | Close |

While it's open the focus stays on the window you were in, wherever you move or click the cursor, so you can type by clicking the keys. To type somewhere else, move the focus with PS / Xbox and the d-pad, or close the keyboard first.

It opens with the letters; **123** has the numbers and symbols (**#+=** the rest of them) and **Fn** has F1–F12, Esc, Tab, the arrows and Ctrl, Alt and Super, so shortcuts and Hyprland's keybinds work. A modifier counts for the next key, also on another page (the Fn key shows it); press it twice to lock it. The emoji key opens the emoji page (paste what you pick), and **Up** / **Down** sends the keyboard to the other end of the screen. There are no accented letters, as the US layout has none. `qs ipc call keyboard toggle` opens it without a controller. It needs write access to `/dev/uinput`, which the udev rules of Steam or Sunshine give. Turn it off with **Controller navigation** under Settings → Settings → Shell (persisted to `~/.config/quickshell/gamepad-nav`). Needs `python-evdev`.

**Settings → Controller → Buttons and shortcuts**, there while a controller is connected, shows what every button does with PS / Xbox held, in the menu and on the keyboard. The drawing follows your controller: press or hover something to have it explained. Nothing you press there happens for real, except ○ / B (back) and L1 / R1 (switch tabs). With a keyboard: ← → for the tabs, ↑ ↓ for the buttons.

**Unlock with the controller**, below it, sets a series of buttons that unlocks the [lock screen](lock-screen.html).

While a panel or the keyboard is open, or PS / Xbox is held, other apps don't get the controller's input, games using Steam Input included. Steam itself still does, and so do games that read the controller directly (hidraw); start such a game with `SDL_JOYSTICK_HIDAPI=0` to stop that.

### Pages

| Page | Access | Contents |
|---|---|---|
| Main | Default | Menu of all sections, fuzzy-searchable |
| Settings | Main → Settings | **Appearance** - color palette, bar layout; **Displays** - per-monitor scale, enable/disable, arrangement; **Mouse** - pointer speed, natural scrolling, scroll speed; **Touchpad** (only when one is detected) - natural scrolling, scroll speed; **Windows** - tiling layout, blur; **Shell** - bar text size, Vim keys |
| Color palette | Settings → Color palette | 17 built-in palettes plus the one extracted from your wallpaper |
| Bar layout | Settings → Bar layout | Place each bar module left, center or right, or turn it off |
| Arrangement | Settings → Arrangement & workspaces (only with more than one monitor) | Place monitors beside each other and assign workspaces to them |
| Connections | Main → Connections | Links to **Wi-Fi** (with the connected network), **Bluetooth** (on/off and how many devices are connected) and **VPN** (the server in use) |
| Wi-Fi | Connections → Wi-Fi | Networks, connected first, then by signal. Enter connects / disconnects (asks for a password on a new secured network), `R` rescans, `Del` forgets the selected network |
| Bluetooth | Connections → Bluetooth | Power, discovery and visibility toggles, **My devices** with connection state and battery, **Nearby** devices found while the page is open. Enter connects / disconnects / pairs, `R` toggles searching, `Del` forgets the selected device, `→` (or the chevron) opens a device's page |
| VPN | Connections → VPN | Proton VPN. Signed out: **Sign in**, which asks for your username, password and then the code from your authenticator app (or a security key touch / PIN; `Tab` switches to a code); `Ctrl+V` pastes. Signed in: an on/off switch (Enter connects to the fastest server), **Countries** (Enter or `→` opens the country), **Sign out**. `R` refreshes. Country and server choice need a paid plan |
| VPN country | Connections → VPN → a country | **Fastest server in <country>**, then every server there, best first: name, city (and entry country for Secure Core), feature tags (P2P, Streaming, Tor, Secure Core, Free) and a load meter; servers in maintenance are dimmed. Enter connects (or disconnects from the server in use), `R` reloads |
| Bluetooth device | Connections → Bluetooth → `→` on a paired device | Battery meters (per pod and case for AirPods via librepods), connect/disconnect, use as audio output, audio profile (high fidelity vs headset with microphone, per codec), connect automatically (trusted), block, forget |
| Developer | Main → Developer | Links to **Git**, **Docker** and **Claude usage**, each with a one-line summary |
| Git | Developer → Git | **Choose repositories**, **Fetch remotes**, then each shown repo under `~/dev` with its branch, changed files, commits to push and commits to pull; Enter on a repo opens Kitty in it |
| Docker | Developer → Docker | Compose stacks with CPU, memory and running/total containers, then containers not started by compose; Enter (or `→`) on a stack expands it to **Stop / Start / Restart stack** and its containers, Enter on a container starts or stops it |
| Claude usage | Developer → Claude usage | **Refresh usage** (asks right away), then each usage limit with a meter, its percentage and reset time |
| Choose repositories | Developer → Git → Choose repositories | A switch per repo under `~/dev`; only switched-on repos appear on the Git page and in the Git bar module |
| Clipboard | Main → clipboard | Browse and re-copy clipboard history entries |
| Apps | Main → apps | Browse and launch `.desktop` applications |
| Notifications | Main → notifications | Full notification history; Enter dismisses, `Ctrl+C` copies the selected entry's summary and body |
| Tiling layout | Settings → Tiling layout | Switch between dwindle, master, scrolling, monocle |

### Special Search Behaviors

- **Absolute path** (starts with `/` or `~/`) - switches to filesystem browser mode, navigating directories. `Enter` opens the file with `xdg-open`.
- **Math expression** (`5 * (3 + 2)`, `2^16`) - evaluates and shows result. `Enter` copies the result to clipboard.
- **No results** - shows a "search web" fallback that opens DuckDuckGo.

---

## Internals

**File:** `quickshell/windows/SettingsWindow.qml`

### Window and Focus

`SettingsWindow` is a plain `Item`, not a window. `shell.qml` creates one instance and, when it opens, records the focused monitor as `hostMonitor`. A `Binding` reparents the item into that monitor's center notch, which grows around it (see [Bar → Expanding notch](bar.html)). The overlay is 560 px wide, and its height follows the current page: `keyNav.pageHeight` takes the page's list position plus its `contentHeight` (and the hint line on the Wi-Fi, Bluetooth, Git and Docker pages), clamped between `minHeight` (220) and `maxHeight` (480). Longer lists scroll inside the 480 px. The notch animates between heights as you change pages or search results come in.

While a panel is open, the bar's `PanelWindow` takes exclusive keyboard focus (`WlrLayershell.keyboardFocus`), and a `HyprlandFocusGrab` closes it when you click anywhere outside. An 80ms timer delays the grab to avoid input race conditions.

### Controllers

`scripts/gamepad.py` reads every gamepad's evdev device, grabs them and Steam's virtual pads while the shell is being used (`Shield`; on letting go it replays what changed, so games don't see buttons stuck), and prints JSON lines for the `Controllers` singleton, which tells it over stdin whether a panel is open. `shell.qml` handles the menu button, app launcher, volume and the chords (`padChords`, run with `hyprctl dispatch`), and passes the rest to `padKey()` of the open panel, which calls the same `handleKey()` as the keyboard. The on-screen keyboard (`windows/OnScreenKeyboard.qml`) sends its keys back through `Controllers.typeKey()`, and the script types them with a virtual uinput keyboard; its layer-shell window covers the screen, lets clicks through around the keyboard, and takes no keyboard focus. `focusLock` in `shell.qml` sets Hyprland's `follow_mouse` to 3 (the cursor never changes the focus) while it's open and puts the old value back after. `Controllers.inUse` stays true for a minute after the last input and holds an `IdleInhibitor`, because Hyprland doesn't count a controller as activity.

The timings are at the top of `gamepad.py` (`GUIDE_PRESS`, `REPEAT_DELAY`, `REPEAT_EVERY`). Its loop must never wait for anything: every button waits along. Searching for Bluetooth devices makes a wireless controller lag, so with one connected the Bluetooth page stops searching after 12 seconds.

`windows/ControllerGuide.qml` is the interactive overview. While its page is open (`Controllers.guideOpen`, `open 3`) `gamepad.py` sends no keys or chords, only which buttons are held and where the sticks are (`Controllers.held`, `leftStick`, `rightStick`, `buttonDown`). Its texts are written out in `modes`: change them along with `padChords`, `padKey` or `BUTTONS`.

### Page System

Navigation is tracked with:
```qml
property string page: "main"
property var navStack: []
```

Navigating to a sub-page pushes the current page onto `navStack`. Escape pops it. This allows multi-level navigation (e.g. main → appearance → palette). Pages slide in from three nested containers: level 1 (pages opened from the main menu), level 2 (`keyNav.level2Pages`: the appearance pages and the Connections / Developer sub-pages) and level 3 (`keyNav.level3Pages`: Bluetooth device and Choose repositories). `pageParents` names the page above each sub-page, so opening one straight from search or IPC puts its parents on `navStack` and Back walks up through them.

`onPageChanged` triggers side effects: refreshing clipboard, querying monitors, etc.

Connections and Developer are hub pages: `hubItems` lists their sub-pages (`hubChildren`) with a summary each. The Wi-Fi, Bluetooth and VPN pages share one list view and `connItems`, which `connSection` switches between `wifiNetworks`, `btItems` and `vpnItems`; `btItems` reads `Quickshell.Bluetooth` directly (paired sorted by name, nearby in discovery order so rows don't jump). `onConnItemsChanged` keeps the selection on the same network or device, or on the first row if you haven't moved. The `openBluetooth` IPC call (and the Bluetooth bar module) opens the Bluetooth page. Bluetooth discovery starts when that page opens and stops when it closes, unless something else had already started it. Pairing a device trusts and connects it once `paired` flips. The device page (`bt_device`, a level-3 page) gets audio profiles from `pactl -f json list cards` (the `bluez_card.<MAC>` card) and sets them with `pactl set-card-profile`; the output row finds the device's PipeWire sink by MAC and sets `Pipewire.preferredDefaultAudioSink`. There is no BlueZ agent, so devices that need a PIN or passkey confirmation fail to pair here; use `bluetoothctl` or `blueman-manager` for those.

The VPN page reads the `ProtonVpn` singleton (see [Bar Modules → VPN](bar-modules.html)), whose `pageOpen` is set while Connections or the VPN page is open. Its sign-in prompt reuses the Wi-Fi password panel: `vpnFormStep` collects the username and password, then `vpnPromptStage` follows `ProtonVpn.signinStage` (code, PIN, touch, insert) while `protonvpn signin` runs. Leaving the page or pressing Escape kills the sign-in. The country page (`vpn_country`, level 3) lists `ProtonVpn.servers`, which `protonvpn-status.py --servers XX` reads from the server list the CLI caches in `~/.cache/Proton/VPN/serverlist.json` (sorted by Proton's score, which is what "fastest" picks); a server connects with `protonvpn connect <name>`, the fastest row with `--country`. The `openVpn` IPC call (and clicking the VPN bar module while signed out) opens the page.

The Developer pages read the `GitRepos`, `DockerStatus` and `ClaudeUsage` singletons that also back the bar modules (see [Bar Modules](bar-modules.html)). While a singleton's page (or the Developer page, which summarises all three) is open, the settings window sets its `pageOpen`, so it polls even when the bar module is turned off.

The Git, Docker and Claude usage pages share one list view and `devItems`, which `devSection` switches between `GitRepos.shown`, `DockerStatus.composeStacks` plus loose containers, and `ClaudeUsage.limits`. The Settings page's Appearance rows are `nav` entries in `systemSettingItems` that open the palette and bar layout pages.

Everything on these pages is searchable. Pages that aren't in the main menu (Wi-Fi, Bluetooth, VPN, Git, Docker, Claude usage, Choose Git repositories) are listed in `searchOnlyPages`, and their results show where they live ("Developer › Git"). `pageRowIndex` adds the rows that aren't things of their own: the Bluetooth power, search and visibility toggles, Connect / Disconnect VPN, Sign in to / out of Proton VPN, Fetch Git remotes, Refresh Claude usage and each Claude limit; picking one opens its page with that row selected. Wi-Fi networks, Bluetooth devices, VPN countries and servers, Git repos and Docker stacks/containers are search results of their own: a VPN country (by name or two-letter code) connects to its fastest server, or opens its server list when you're already connected there; typing a server name with its `#` (`nl#67`, `is-nl#1`) loads that country's servers and lists the matching ones, which connect on Enter; a network or device connects, a repo opens Kitty in it, a stack or container opens the Docker page with that stack expanded. All three developer singletons refresh whenever the overlay opens, so search sees current data even with their bar modules off.

### Fuzzy Search

Items are scored with a simple fuzzy matcher:

```qml
function fuzzyScore(query, str) {
    if (str === query) return 100
    if (str.startsWith(query)) return 50
    // sequential character match
    let qi = 0
    for (let i = 0; i < str.length && qi < query.length; i++) {
        if (str[i] === query[qi]) qi++
    }
    return qi === query.length ? 10 : 0
}
```

All items across the current page are filtered and sorted by score. Score 0 = hidden.

### Filesystem Browser

When `searchQuery` starts with `/` or `~/`:
```qml
property bool isPathMode: searchQuery.length > 0 && (searchQuery[0] === "/" || searchQuery.startsWith("~/"))
```

`pathDir` (everything up to the last `/`) is passed to `ls -1p` to list directory contents. Results are filtered by `pathFilter` (everything after the last `/`). `Enter` on a directory appends it to `searchQuery`; on a file calls `xdg-open`.

### Math Evaluator

If no other results match, the query is evaluated with `eval()` inside a try/catch. `^` is replaced with `**` for exponentiation. If the result is a finite number, it's shown and `Enter` copies it via `wl-copy`.

### System Settings

On the System page, Left / Right (or `h` / `l`) adjust the selected slider or scale. On any other row they go back / open as usual. Enter or a click flips a switch, steps through the scale chips, or opens a sub-page.

The current values are read from Hyprland itself: `hyprctl -j getoption` for each input, blur and layout option (the value is under a `bool`, `float`, `int` or `str` key depending on the option's type), `hyprctl -j devices` to decide whether to show the Touchpad section, `hyprctl -j monitors all` for monitors (including disabled ones) and `hyprctl -j workspacerules` for workspace assignments.

Input, blur, layout and workspace changes are applied live with `hyprctl eval` (a Lua snippet such as `hl.config({ input = { sensitivity = -0.4 } })`). Monitor changes (scale, enable/disable, position) are applied with `hyprctl reload`, after which the monitor list is read back so it shows the scale Hyprland actually used.

After every change the overlay regenerates `~/.config/hypr/user-settings.lua` from the live state: one `hl.monitor` line per connected monitor (mode including refresh rate), any `hl.monitor` lines for monitors that aren't connected right now (kept unchanged), the workspace rules, the tiling layout, the mouse and touchpad options and blur. The file isn't written until all of that state has been read, so a change made right after the shell starts can't fill it with defaults. Since the file is generated, manual edits to it are overwritten.

### Monitor Arrangement

The Arrangement page draws each monitor at its logical size (pixels ÷ scale) and position. The arrow keys place the selected monitor directly to the left of, right of, above or below the other enabled monitors (top/left aligned), and the layout is then shifted so it starts at `0x0`. There are no gaps or overlaps to fix by hand. `Tab` selects the next monitor and `0`–`9` assigns that workspace to it.

### Wi-Fi (Connections → Wi-Fi)

Network list is fetched with:
```bash
nmcli -e no -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list
```

Results are deduplicated by SSID and sorted - connected network first, then descending signal strength. Signal strength is shown as `▂▄▆█` bars colored green / yellow / teal / red by level.

**Keybinds on a Wi-Fi row:**

| Key | Action |
|---|---|
| `Enter` | Connect (open networks) / disconnect (active network) / open password prompt (secured) |
| `r` | Force rescan via `nmcli dev wifi rescan` then refresh list |
| `Delete` | Forget the selected network (`nmcli connection delete`) |

**Password prompt** - pressing Enter on a secured, unconnected network opens a modal overlay. Type the password (shown as `•` dots with a blinking cursor) and press Enter. Leaving the field empty and pressing Enter tries saved credentials. Escape cancels. `nmcli` stderr is shown in red if the connection fails.

### Wallpaper Index

`scripts/wallpaper_index.py` is the one place that lists wallpapers. It walks `~/wallpapers` recursively, following symlinks (with loop protection) and skipping hidden files and folders such as `.thumbs`. Each wallpaper is identified by its path relative to `~/wallpapers` (`nature/forest/pine.jpg`), so files at the top level keep their plain names. Its tags are the folders it sits in, lowercased (`nature`, `forest`). Tags are derived on every run and never stored, so moving a file to another folder retags it. Folders are the only source of tags; the picker builds one category per folder name.

Without arguments it prints `{"files": [...], "tags": {...}}`; `--list` prints one path per line and `--tag TAG` the paths carrying that tag. The users:

- **Wallpaper picker** (`WallpaperPicker.qml`): on every open, `gen-thumbs.sh` runs first, then the index is read and one category is built per tag.
- **Search** (`SettingsWindow.qml`, `listProc`): re-read each time the overlay opens; results are labelled with the relative path.
- **Alt + R** (`random-wallpaper.sh`): uses `--tag` for the pinned category.

`gen-thumbs.sh` mirrors the folder tree under `~/wallpapers/.thumbs/`, only regenerating thumbnails older than their image, and deletes thumbnails (and empty folders) whose wallpaper is gone.

### main-items Persistence

The order of items in the main menu is stored in `~/.config/quickshell/main-items` as a space-separated list. `Shift+Up`/`Shift+Down` reorders the in-memory array and immediately rewrites the file.

---

[← Lock Screen](lock-screen.html) • [IPC & Shell Root →](ipc.html)
