---
layout: home
title: Bar Modules
---

# Bar Modules

Each module is an independent QML file extending `BarText` (or `Item` for drawn modules like workspaces, battery and network). Each module can be placed left, center or right, or turned off, via **Settings → Settings → Bar layout**.

---

## CPU (`CpuModule.qml`)

**User:** Shows aggregate usage as `CPU 42%` (the caption is dim, the value turns red above 80%). Hover to see a per-core bar chart and top 5 processes by CPU.

**Internals:** Polls `/proc/stat` every 2s via `grep '^cpu' /proc/stat`. The first line is the aggregate; remaining lines are per-core. Usage delta:

```
usage = (dTotal - dIdle) / dTotal * 100
```

where `dIdle = idle + iowait` and `dTotal` is sum of all fields. Previous snapshot is stored in `prevStat` / `coreStat`. Top processes use `ps --sort=-pcpu`, run only while the popup is open, refreshed every 3s.

---

## Memory (`MemoryModule.qml`)

**User:** Shows used memory as `MEM 27%`. Hover to see used/total GB, a usage bar and top 5 processes by RSS.

**Internals:** Reads `/proc/meminfo` every 5s with `awk '/MemTotal:/{t=$2} /MemAvailable:/{a=$2}'`. `MemAvailable` accounts for page cache and reclaimable slabs, giving a realistic "actually available" figure. Used = Total - Available. Top processes use `ps --sort=-rss` in MB, run only while the popup is open.

---

## GPU (`GpuModule.qml`)

**User:** Shows NVIDIA GPU utilization as `GPU 34%`. Hover for utilization bar + VRAM usage + top GPU processes by VRAM.

**Internals:** Runs `nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total --format=csv,noheader,nounits` every 2s. Falls back to `0, 0, 0` if `nvidia-smi` is absent. Top GPU processes use `nvidia-smi --query-compute-apps=name,used_memory`, run only while the popup is open, refreshed every 4s. Meter thresholds: yellow at 50%, red at 80%.

---

## Git (`GitModule.qml` + `GitRepos.qml`)

**User:** A Git glyph that dims when every repo is clean. Hover for the shown repos under `~/dev` that need attention (or failed to fetch) with their branch and counters: a pencil for changed and untracked files, ↑ for commits to push, ↓ for commits to pull. Clean repos are left out. The refresh button fetches all remotes. Click a repo to open Kitty in it. Choose which repos are tracked in **Settings → Developer → Git → Choose repositories**; the same list is browsable from **Settings → Developer → Git**, and every repo is searchable.

**Internals:** `scripts/git-status.py` runs `git status --porcelain=v2 --branch` in every directory under `~/dev` with a `.git`, 8 at a time, and prints JSON (`branch`, `upstream`, `ahead`, `behind`, `changed`, `untracked`, `error`). With `--fetch` it first runs `git fetch --prune` with `GIT_TERMINAL_PROMPT=0` and SSH in batch mode, so a remote that needs a password fails (`fetch failed`) instead of hanging. The `GitRepos` singleton re-reads local state every 30 s and fetches every 10 min (and once when the module is turned on). Hidden repo names are stored one per line in `~/.config/quickshell/git-hidden-repos`, so new repos show up by default.

---

## Docker (`DockerModule.qml` + `DockerStatus.qml`)

**User:** The Docker whale, with a yellow "!" when a stack is partly down or a red one when a container is unhealthy. The whale dims when nothing runs or Docker isn't reachable. Hover for every stack with a status dot (green all up, yellow partly up or unhealthy, grey stopped), its total CPU and memory use and running/total count. Click a stack to expand its containers with their CPU, memory and status. Hovering a stack or container shows a stop/start button. Containers not started by compose are listed under **Other containers**. **Settings → Developer → Docker** shows the same with keyboard control, and stacks and containers are searchable.

**Internals:** `scripts/docker-status.py` runs `docker ps -a --format json` and groups the containers by their `com.docker.compose.project` label. The `DockerStatus` singleton polls it every 10 s, every 3 s while the popup or settings page is open. CPU and memory come from `docker-status.py --stats` (`docker stats --no-stream`), which samples for about 2 s, so the singleton runs it as a separate process and only while the popup or settings page is open. A stack's usage is the sum of its running containers; CPU is Docker's percentage of one core, so it can pass 100%. Stack actions run `docker compose -p <project> start|stop|restart`, which works from the project name alone, without the compose file. Container actions run `docker start|stop <id>`. A stack or container with an action in flight shows a spinner and refreshes when the command exits.

---

## VPN (`VpnModule.qml` + `ProtonVpn.qml`)

**User:** A Proton VPN shield: locked and in the accent colour with the server's country code while connected, crossed out and dimmed while not, pulsing while connecting or disconnecting. Click it to connect to the fastest server or to disconnect; while signed out it opens **Settings → Connections → VPN** to sign in. Hover for a connect switch, the server, protocol and a load meter, the error of the last failed command, and links to connect/disconnect and to choose a country (or sign in) on the VPN page. Shown in the center by default; move or hide it in **Settings → Settings → Bar layout**. Needs `proton-vpn-cli`.

**Internals:** Everything goes through the `protonvpn` CLI. `scripts/protonvpn-status.py` runs `protonvpn info` and `protonvpn status` side by side (each takes about half a second) and prints the account and connection as JSON; with `--countries` it adds `protonvpn countries list`. The singleton fetches the countries once per session after it sees you signed in, so search can find them. With `--servers XX` the script instead reads that country's servers from the list the CLI caches in `~/.cache/Proton/VPN/serverlist.json`, sorted by Proton's score. The `ProtonVpn` singleton doesn't poll that: it checks every 5 s (2 s while the popup or page is open) whether the `proton0` interface exists and only re-reads the status when that changes, after an action, when the popup or the VPN page opens, and on `R`. Connect, disconnect and sign out run `protonvpn connect [--country XX]`, `protonvpn disconnect` and `protonvpn signout`; a failure shows the CLI's `Error:` line. Signing in runs `protonvpn signin <user>` under `setsid` so it has no terminal, which makes its `getpass` prompts read from stdin. The singleton watches the output (unbuffered, read as it arrives) for its prompts and answers them: the password is written as soon as `Password:` appears and then forgotten, and `2FA Token`, `Security key PIN`, `Waiting for security key` and `No security key detected` switch `signinStage`, which the settings page turns into the matching prompt. Choosing an authenticator code instead of a security key restarts the sign-in with `--totp`. The CLI keeps the session in the system keyring, so it survives restarts.

## Claude (`ClaudeModule.qml` + `ClaudeUsage.qml`)

**User:** The Claude Code mascot inside a ring gauge that fills clockwise with how much of the 5-hour Claude session limit is used. The ring turns yellow at 70% and red at 90%, and breathes from 90% on. The mascot takes the same colours for whichever limit is fullest (so a nearly used-up week shows even when the session is fresh), hops whenever session usage goes up, and dims until there is any data. Hover for every limit your plan reports (session, week, and the per-model weekly limits) as a meter with its reset time, and when the numbers were last updated. The refresh button asks again right away. Off by default; turn it on in **Settings → Settings → Bar layout**.

To keep the numbers current while Claude Code's login token is expired, let your Claude Code status line pass them on. Add this to the status line script, after it reads its input into `$input`:

```sh
printf '%s' "$input" | python3 ~/.config/quickshell/scripts/claude-usage.py --statusline &
```

**Internals:** `scripts/claude-usage.py` asks `api.anthropic.com/api/oauth/usage`, the undocumented endpoint behind Claude Code's `/usage`, with the OAuth token from `~/.claude/.credentials.json`. It never refreshes the token, so it can't interfere with Claude Code's own login. An expired token just skips the request. It asks at most every 5 minutes (30 s for the refresh button) and saves the result in `~/.config/quickshell/claude-usage`; otherwise it prints what is saved there. With `--statusline` it reads Claude Code's status line JSON from stdin and saves its `rate_limits` into the same file, so the bar falls back to the numbers from your last Claude Code session. A limit whose reset time has passed shows 0%. The `ClaudeUsage` singleton runs the script every minute while the module is on the bar or **Settings → Developer** (or its Claude usage page) is open, and when the popup or the settings overlay opens.

---

## Battery (`BatteryModule.qml`)

**User:** A drawn battery whose fill tracks the charge: green while charging, red at 15% or lower. Hidden on machines without a battery. Hover for the percentage and time remaining/to full.

**Internals:** Uses `Quickshell.Services.UPower` - Quickshell's native UPower D-Bus binding. The `UPower.displayDevice` represents the primary battery. Percentage is read from `device.percentage` (normalized to 0–100 with an energy fallback if the value is in 0–1 range). Time remaining comes from `device.timeToEmpty` / `device.timeToFull` (seconds), formatted to `Xh Ym`. State enum `UPowerDeviceState` drives the fill color and popup text.

---

## Clock (`ClockModule.qml`)

**User:** Shows `HH:MM`. When a digit changes it rolls over like an odometer. Hover to see the date and a calendar of the current month with today highlighted.

**Internals:** A 1s `Timer` updates a `now` date; the bar and popup format it with `Qt.formatTime` / `Qt.formatDate`. The time is drawn by `components/RollingText.qml` (also used by the popup header and the lock-screen clock): one clipped slot per character, and when a character changes the old glyph slides up and fades while the new one rises in with a slight `OutBack` overshoot, staggered right-to-left by 70 ms. The month grid is computed in QML (Monday first). No system calls - all in-process.

---

## Audio (`AudioModule.qml`)

**User:** A speaker whose sound-wave arcs show the volume (one to three arcs lit) and pulse with the live output: louder sound lights the arcs from the inside out and nudges them outward, and the outer arc turns red when clipping. Muted, the arcs fade and a cross appears. Scroll to change volume, click to mute, right-click to open `pavucontrol`. Hover for a master volume slider (up to 150%), the output and input device pickers, and per-app volume sliders, each with a live level meter. Click a picker to expand the list of devices and click one to switch to it.

**Internals:** Uses Quickshell's PipeWire binding. `Pipewire.defaultAudioSink` is kept alive with `PwObjectTracker`. Per-app streams are collected by watching `Pipewire.nodes` for `PwNodeType.AudioOutStream`. The same pass collects hardware devices (nodes with `audio` that are not streams), split by `isSink` into outputs and inputs. Picking one sets `Pipewire.preferredDefaultAudioSink` / `preferredDefaultAudioSource`. Only one picker is open at a time (`openPicker`), and it closes when the popup does. Node changes are debounced with `Qt.callLater` to batch rapid updates into a single refresh. Live levels come from `PwNodePeakMonitor`: the loudest channel peak is mapped from -6..0 dBFS onto 0..1 (`peakToLevel`). The bar speaker is drawn with `QtQuick.Shapes` (a cone plus three `PathAngleArc`s). The level is scaled by the sink volume and spread over the arcs (`level * 3 - index`), and each arc's opacity and small outward offset follow its share, with a longer decay on the outer arcs. The sink monitor pauses while muted, and the per-stream monitors only run while the popup is open.

The master volume slider allows dragging to 150% (red fill above 100%). The popup height follows its content.

---

## Music / MPRIS (`MusicModule.qml`)

**User:** Shows 5 animated bars while music plays, short dim bars when paused, hidden when stopped. Hover for a card with the album art on the left and the title, artist, album and player name, a seekable progress line and transport controls on the right. The card background is tinted with a blurred copy of the cover.

**Internals:** Uses `Quickshell.Services.Mpris`. The popup sets `popupWidth: 372`, which the hover card in `shell.qml` uses instead of its default 300px width. The cover is clipped by a `ClippingRectangle`, and the background is a `MultiEffect` blur of the cover at 35% opacity, clipped to the card's rounded shape by another `ClippingRectangle`. The blurred image is oversized by 48px on each side so its fading edges fall outside the clip. Player selection prefers a playing player, falls back to any player. A 50ms `Timer` drives 5 amplitude values using offset sine waves:

```js
amps[i] = base_i + range_i * Math.abs(Math.sin(phase * freq_i + offset_i))
```

Each bar has a different frequency and offset to avoid lockstep movement. Seek position is tracked locally with a 500ms `Timer` that increments `displayPos`, avoiding polling the player process constantly.

---

## Bluetooth (`BluetoothModule.qml`)

**User:** A Bluetooth glyph: dim when off, a "connected" variant when a device is connected. Hover for an on/off switch and your paired devices (connected first, with battery level when the device reports it). Click a device to connect or disconnect it. Clicking the bar glyph, or "Bluetooth settings" in the popup, opens **Settings → Connections → Bluetooth** for scanning, pairing and forgetting devices.

**Internals:** Uses Quickshell's native `Quickshell.Bluetooth` binding. `paired` is a binding over `Bluetooth.defaultAdapter.devices.values` filtered on `paired || connected`; because the binding reads each device's properties, it re-evaluates on any connection change. Device glyphs come from `Theme.deviceIcon()`, which maps BlueZ icon names (`audio-headset`, `input-mouse`, …) to `Theme.icons`. The toggle sets `defaultAdapter.enabled`, or, when the adapter is blocked by rfkill, runs `scripts/bt-unblock.sh`, which lifts the soft block and then powers it on (a hardware block gets a notification instead); device rows call `connect()` / `disconnect()`. The settings link calls `settings openBluetooth` over IPC.

`shell.qml` runs an `Instantiator` over the adapter's devices and sends a `notify-send` warning once when a connected device drops to 15% battery.

**AirPods:** while [librepods](https://github.com/librepods-org/librepods) is running (autostarted with `--hide`), the popup and settings show left, right and case levels for connected AirPods / Beats (`L 85% · R 90% · C 40%`). librepods has no API, so `scripts/librepods-battery.sh` reads its StatusNotifierItem tooltip (`Battery Status: Left: N%, Right: N%, Case: N%`, or `Headset: N%` for AirPods Max) off the session bus. The `LibrePods` singleton polls it every 20 s (and on opening Connections or a device page), treats 0 as "unknown", and warns once at 15%. librepods doesn't report charging state, so neither does the shell.

**Controllers:** BlueZ doesn't report the battery of game controllers, but the kernel does, so the popup and settings take it from the `Controllers` singleton (matched by address, see [Settings Overlay](settings-overlay.html)). It warns once at 15%, USB controllers included.

**Audio profile guard:** WirePlumber remembers each Bluetooth card's last profile. If that ends up as `off` (librepods' ear detection can leave it there), headphones connect without an output. `shell.qml` runs `scripts/bt-audio-guard.sh`, which follows `pactl subscribe` and, whenever a Bluetooth card appears with profile `off`, switches it to its highest-priority available profile (A2DP before headset mode). It only acts on newly connected cards, so turning the profile off while connected still works.

Other battery levels come from BlueZ's `Battery1` interface. Headphones report theirs through PipeWire, which needs BlueZ experimental features: set `Experimental = true` under `[General]` in `/etc/bluetooth/main.conf` and restart `bluetooth.service`.

---

## Network (`NetworkModule.qml`)

**User:** Wi-Fi shows as four signal bars, Ethernet as a cable glyph, no connection as a crossed-out Wi-Fi glyph. Hover for the network name, signal strength and IP address. Click opens `nm-connection-editor`.

**Internals:** Two shell processes run at startup and every 10s:

- **SSID/signal/type:** `nmcli -t -f ACTIVE,SIGNAL,SSID dev wifi list --rescan no` reads the active Wi-Fi network from NetworkManager's cache (no rescans). If there is none, `nmcli -t -f TYPE,STATE dev` checks for a connected ethernet device.
- **IP:** `ip -4 addr show $(ip route | awk '/default/{print $5; exit}')` - resolves the default route's interface then reads its IPv4 address.

Signal strength maps to 1–4 bars at 25/50/75%.

---

## Sleep Inhibit (`InhibitModule.qml` + `InhibitState.qml`)

**User:** A coffee cup in the bar. Dim when inactive, accent-colored when active. Click to toggle. Prevents the system from sleeping or locking while active.

**Internals:** `InhibitState.qml` is a `pragma Singleton` holding a single `inhibited: bool`. `InhibitModule.qml` reads and writes it on click.

The actual inhibition uses Quickshell's `IdleInhibitor` (from `Quickshell.Wayland._IdleInhibitor`), which implements the `zwp_idle_inhibit_manager_v1` Wayland protocol:

```qml
IdleInhibitor {
    enabled: InhibitState.inhibited
    window:  root.Window.window
}
```

When `enabled` is true, the compositor is notified via the protocol and suppresses all idle timeouts - no `systemd-inhibit` or shell commands involved.

---

## System Tray (`TrayModule.qml`)

**User:** Shows 16×16 icons for any `StatusNotifierItem` application. The tray is always the rightmost module in its notch. Left-click activates the item. For AppIndicator items such as Steam and Solaar it opens the app's main window instead, middle-click runs its secondary action, right-click opens its menu below the bar, and scrolling is passed to the item. Hover to see the item's tooltip. Items that need attention get a pulsing accent dot.

**Internals:** Uses Quickshell's `SystemTray.items` model, filtered through a `ScriptModel` to drop the Ids in `hiddenIds` (`librepods`, which only runs so the Bluetooth module can read AirPods battery). Items built on (Ayatana) AppIndicator, such as Steam and Solaar, never pass `Activate` on to the app (Steam's doesn't even implement it), and Quickshell can't tell them apart. So whenever the item set changes, `scripts/tray-appindicators.sh` lists the registered items over D-Bus (`busctl`) and prints the Ids of those under `/org/ayatana/NotificationItem/`. Left click on those launches the app's desktop entry (looked up by Id, by Id without `indicator-`, then by title through `DesktopEntries`). Single-instance apps respond by raising their running window. If no entry is found, the menu opens instead. The tray touches `DesktopEntries.applications` at startup because Quickshell only scans desktop files on first use. The tricky part is icon resolution - Qt's `image://icon/` provider is unreliable for tray icons, so `TrayModule` implements a manual fallback chain:

1. Absolute path (`/...`) → `file://` URL
2. `file://` URL → used directly
3. Non-`image://icon/` URL → used directly
4. `image://icon/name?path=dir` → tries `dir/name.png`, then `dir/name.svg`, then strips the path hint
5. Named icon → probes 12 specific directories in Papirus and Breeze icon themes (panel, status, apps, actions, devices, places contexts at 16px) in order, then falls back to the `image://icon/` provider, then gives up

The `_fb` (fallback index) counter increments on each `Image.Error` status until a source loads or all candidates are exhausted.

---

## Workspaces (`WorkspacesModule.qml`)

**User:** One dot per workspace on the current monitor; the focused workspace stretches into an accent-colored pill. Click a dot to switch.

**Internals:** Uses `Quickshell.Hyprland.workspaces` as the Repeater model, filtered by `modelData.monitor === root.monitor` (special workspaces with negative ids are hidden). Each dot animates its width when it gains or loses focus.

The workspace dots double as the notification center - hovering opens a popup with the 5 most recent notifications (see [Notifications](notifications.html)).

---

## App Launcher (`list_apps.py`)

**User:** Used internally by the Settings overlay's **Apps** page. Not a bar module - runs in the background when the apps page opens.

**Internals:** Scans `/usr/share/applications/*.desktop` and `~/.local/share/applications/*.desktop`. For each file, parses only the `[Desktop Entry]` section, reading `Name`, `Exec`, `Icon`, `Terminal`, `NoDisplay`, and `Type`. Filters out entries with `NoDisplay=true` or `Type != Application`. Outputs one tab-separated line per app:

```
Name\tExec\tIcon\tTerminal
```

Results are sorted case-insensitively. The settings overlay reads this output, renders app icons, and launches entries by executing the `Exec` field (with `%f`, `%u`, etc. placeholders stripped).

---

[← Bar](bar.html) • [Notifications →](notifications.html)
