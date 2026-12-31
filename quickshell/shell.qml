//@ pragma UseQApplication
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Wayland
import Quickshell.Wayland._IdleInhibitor
import Quickshell.Services.Notifications
import QtQuick
import "./components"
import "./modules"
import "./windows"

ShellRoot {
    id: root

    property bool settingsOpen: false
    property bool sessionLocked: false
    property bool barVisible: true
    property bool wallpaperPickerOpen: false
    property bool keyboardOpen: false
    property real keyboardToggled: 0
    function toggleKeyboard() {
        keyboardToggled = Date.now()
        keyboardOpen = !keyboardOpen && !sessionLocked
    }
    onSessionLockedChanged: if (sessionLocked) keyboardOpen = false

    // Countdown before the screens go off: hypridle calls `idle warn <s>`
    // shortly before its timeout and `idle cancel` on any input.
    property bool idleWarning: false
    property real idleDeadline: 0
    property real idleDuration: 1
    property int idleRemaining: 0
    property real idleFraction: 0

    // Monitor whose center notch hosts the settings / wallpaper panel.
    property string hostMonitor: ""

    function _claimHost() {
        hostMonitor = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }

    // Only one large panel at a time.
    onSettingsOpenChanged: if (settingsOpen) { wallpaperPickerOpen = false; _claimHost() }
    onWallpaperPickerOpenChanged: if (wallpaperPickerOpen) { settingsOpen = false; _claimHost() }

    signal clipboardCopied()

    IpcHandler {
        target: "settings"

        function toggle()      { root.settingsOpen = !root.settingsOpen }
        function open()        { root.settingsOpen = true }
        function openApps()    { settingsWindow.navigate("apps"); root.settingsOpen = true }
        function openSearch()  { settingsWindow.navigate("search"); root.settingsOpen = true }
        function openEmoji()   { settingsWindow.navigate("emoji"); root.settingsOpen = true }
        function openBluetooth() { settingsWindow.navigate("bluetooth"); root.settingsOpen = true }
        function openVpn()     { settingsWindow.navigate("vpn"); root.settingsOpen = true }
        function close()       { root.settingsOpen = false }
    }

    IpcHandler {
        target: "keyboard"

        function toggle()      { root.toggleKeyboard() }
        function open()        { root.keyboardOpen = !root.sessionLocked }
        function close()       { root.keyboardOpen = false }
        // Steam tried to open its own (see rules.lua). It does on PS + square
        // too, which has toggled ours already; that mustn't undo a close.
        function openForSteam() {
            if (Date.now() - root.keyboardToggled > 2000) root.keyboardOpen = !root.sessionLocked
        }
    }

    IpcHandler {
        target: "vpn"

        // Connects to the fastest server, or disconnects
        function toggle()      { if (ProtonVpn.connected) ProtonVpn.disconnect(); else ProtonVpn.connect("") }
        function connect()     { ProtonVpn.connect("") }
        function disconnect()  { ProtonVpn.disconnect() }
    }

    IpcHandler {
        target: "clipboard"

        function copied() { root.clipboardCopied() }
    }

    IpcHandler {
        target: "lock"

        // Grows the lock screen out of the center notch of each monitor
        function lock() {
            root.sessionLocked = true
            const notches = {}
            for (const p of barVariants.instances)
                if (p.modelData && root.barVisible) notches[p.modelData.name] = { rect: p.notchRect, radius: p.notchRadius, clock: p.clockRect() }
            lockScreen.lock(notches)
        }

        // No snapshot or animation; for locking right before suspend
        function lockInstant() {
            root.sessionLocked = true
            lockScreen.lock(null)
        }
    }

    IpcHandler {
        target: "statusbar"

        function toggle() { root.barVisible = !root.barVisible }
        function show()   { root.barVisible = true }
        function hide()   { root.barVisible = false }
    }

    IpcHandler {
        target: "theme"

        function setCustom() { Theme.loadCustomPalette() }
    }

    IpcHandler {
        target: "osd"

        function brightness(pct: string): void { OsdState.showBrightness(parseInt(pct)) }
    }

    IpcHandler {
        target: "idle"

        function warn(seconds: string): void {
            const s = Math.max(1, parseInt(seconds) || 30)
            root.idleDuration = s * 1000
            root.idleDeadline = Date.now() + s * 1000
            root.idleRemaining = s
            root.idleFraction = 1
            root.idleWarning = true
        }
        function cancel(): void { root.idleWarning = false }
    }

    Timer {
        interval: 250
        running: root.idleWarning
        repeat: true
        onTriggered: {
            const left = root.idleDeadline - Date.now()
            root.idleRemaining = Math.max(0, Math.ceil(left / 1000))
            root.idleFraction = Math.max(0, left / root.idleDuration)
            // In case the cancel never arrives
            if (left < -5000) root.idleWarning = false
        }
    }

    IpcHandler {
        target: "wallpaper"

        function show()   { root.wallpaperPickerOpen = true }
        function hide()   { root.wallpaperPickerOpen = false }
        function toggle() { root.wallpaperPickerOpen = !root.wallpaperPickerOpen }
    }

    IdleWarning {
        shown: root.idleWarning
        remaining: root.idleRemaining
        fraction: root.idleFraction
    }

    LockScreen {
        id: lockScreen
        onLockReleased: root.sessionLocked = false
    }

    // ── Controllers ───────────────────────────────────────────
    // A press of the PS / Xbox button opens the menu, or closes what's open.
    // Everything else goes to the open panel as the key it stands for.
    Binding {
        target: Controllers
        property: "panelOpen"
        value: Theme.gamepadNav && !root.sessionLocked && (root.settingsOpen || root.wallpaperPickerOpen)
    }
    Binding { target: Controllers; property: "keyboardOpen"; value: root.keyboardOpen }
    Binding {
        target: Controllers
        property: "guideOpen"
        value: root.settingsOpen && settingsWindow.page.startsWith("controller") && !root.sessionLocked
    }
    Binding { target: Controllers; property: "lockOpen"; value: root.sessionLocked && Controllers.comboLength > 0 }
    Connections {
        target: Controllers
        enabled: Theme.gamepadNav && !root.sessionLocked
        function onPressed(key, repeat) {
            if (key === "guide") {
                if (root.settingsOpen || root.wallpaperPickerOpen) {
                    root.settingsOpen = false
                    root.wallpaperPickerOpen = false
                } else {
                    root.settingsOpen = true
                }
            } else if (root.keyboardOpen) {
                keyboard.padKey(key, repeat)
            } else if (key === "volumeUp" || key === "volumeDown") {
                const audio = OsdState.sink ? OsdState.sink.audio : null
                if (audio) audio.volume = Math.max(0, Math.min(1, audio.volume + (key === "volumeUp" ? 0.05 : -0.05)))
            } else if (key === "apps") {
                settingsWindow.navigate("apps")
                root.settingsOpen = true
            } else if (root.settingsOpen) {
                settingsWindow.padKey(key)
            } else if (root.wallpaperPickerOpen) {
                wallpaperPicker.padKey(key)
            }
        }
        function onChord(key) {
            if (key === "west" || key === "rightStick") {
                root.toggleKeyboard()
                return
            }
            if (key === "accept") {
                settingsWindow.navigate("apps")
                root.settingsOpen = true
                return
            }
            const action = root.padChords[key]
            if (!action) return
            // An open panel holds the keyboard focus, so let go of that first
            const wasOpen = root.settingsOpen || root.wallpaperPickerOpen
            root.settingsOpen = false
            root.wallpaperPickerOpen = false
            chordTimer.action = action
            if (wasOpen) chordTimer.restart()
            else chordTimer.triggered()
        }
    }
    // PS / Xbox + …, for getting around Hyprland (the keyboard has these in keybindings.lua)
    readonly property var padChords: ({
        up:    'hl.dsp.focus({ direction = "up" })',
        down:  'hl.dsp.focus({ direction = "down" })',
        left:  'hl.dsp.focus({ direction = "left" })',
        right: 'hl.dsp.focus({ direction = "right" })',
        stickUp:    'hl.dsp.window.move({ direction = "up" })',
        stickDown:  'hl.dsp.window.move({ direction = "down" })',
        stickLeft:  'hl.dsp.window.move({ direction = "left" })',
        stickRight: 'hl.dsp.window.move({ direction = "right" })',
        pageUp:     'hl.dsp.focus({ workspace = "r-1" })',
        pageDown:   'hl.dsp.focus({ workspace = "r+1" })',
        volumeDown: 'hl.dsp.window.move({ workspace = "r-1" })',
        volumeUp:   'hl.dsp.window.move({ workspace = "r+1" })',
        top:   'hl.dsp.window.fullscreen()',
        leftStick:  'hl.dsp.window.float({ action = "toggle" })',
        close: 'hl.dsp.window.close()'
    })
    Timer {
        id: chordTimer
        property string action
        interval: 120
        onTriggered: Quickshell.execDetached(["hyprctl", "dispatch", action])
    }

    // While the on-screen keyboard is open the focus stays on the window you're
    // typing in, wherever the cursor goes or clicks, so you can type with the
    // cursor too. Also runs at startup, in case the shell stopped with it open.
    Process {
        id: focusLock
        property bool locked: false
        command: ["hyprctl", "eval", locked
            ? 'qaskadeFollowMouse = qaskadeFollowMouse or hl.get_config("input.follow_mouse"); hl.config({ input = { follow_mouse = 3 } })'
            : 'if qaskadeFollowMouse then hl.config({ input = { follow_mouse = qaskadeFollowMouse } }); qaskadeFollowMouse = nil end']
        running: true
        // One at a time, or quickly opening and closing could end the wrong way round
        function sync() {
            if (running || locked === root.keyboardOpen) return
            locked = root.keyboardOpen
            running = true
        }
        onExited: Qt.callLater(sync)
    }
    onKeyboardOpenChanged: focusLock.sync()

    // On-screen keyboard. The window covers the focused monitor so the keyboard can
    // move around in it, but only the keyboard itself takes clicks. It never takes
    // the focus, or it would be typing to itself.
    PanelWindow {
        id: keyboardWindow
        visible: root.keyboardOpen || keyboard.shown > 0
        mask: Region { item: keyboard.card }
        screen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "qaskade-keyboard"

        OnScreenKeyboard {
            id: keyboard
            anchors.fill: parent
            open: root.keyboardOpen
            stickX: Theme.gamepadNav ? Controllers.stickX : 0
            stickY: Theme.gamepadNav ? Controllers.stickY : 0
            onCloseRequested: root.keyboardOpen = false
            // Picking one copies it
            onEmojiRequested: {
                root.keyboardOpen = false
                settingsWindow.navigate("emoji")
                root.settingsOpen = true
            }
        }
    }

    // Warns once when a connected Bluetooth device drops to 15% battery.
    Instantiator {
        model: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.devices : null
        delegate: QtObject {
            required property var modelData
            readonly property bool low: modelData.connected && modelData.batteryAvailable && modelData.battery <= 0.15
            onLowChanged: if (low) Quickshell.execDetached(["notify-send", "-a", "Bluetooth", "-i", "battery-caution",
                modelData.name + " battery low", Math.round(modelData.battery * 100) + "% remaining"])
        }
    }

    Process {
        command: ["sh", "-c", "pgrep -x awww-daemon > /dev/null || awww-daemon"]
        running: true
    }

    // Bluetooth headphones that reconnect with audio profile "off" get their best profile back
    Process {
        command: ["sh", Quickshell.env("HOME") + "/.config/quickshell/scripts/bt-audio-guard.sh"]
        running: true
    }

    Process {
        command: ["sh", "-c", "last=''; while sleep 0.5; do current=$(wl-paste 2>/dev/null); if [ \"$current\" != \"$last\" ] && [ -n \"$current\" ]; then sleep 0.05; if [ \"$(wl-paste 2>/dev/null)\" = \"$current\" ]; then quickshell ipc -c default call clipboard copied 2>/dev/null || true; last=\"$current\"; fi; fi; done"]
        running: true
    }

    // Single instances, reparented into the host monitor's center notch.
    SettingsWindow {
        id: settingsWindow
        open: root.settingsOpen
        onCloseRequested: { root.settingsOpen = false }
    }

    WallpaperPicker {
        id: wallpaperPicker
        shown: root.wallpaperPickerOpen
        onCloseRequested: { root.wallpaperPickerOpen = false }
    }

    Connections {
        target: settingsWindow
        function onClipboardCopyTriggered() {
            root.clipboardCopied()
        }
    }

    Process {
        id: monitorReenableProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    // Debounce: hotplug events can fire in bursts
    Timer {
        id: monitorReenableTimer
        interval: 1000
        repeat: false
        onTriggered: {
            monitorReenableProc.command = ["sh", "-c", "sh \"$HOME/.config/quickshell/scripts/monitor-guard.sh\""]
            monitorReenableProc.running = false
            monitorReenableProc.running = true
        }
    }

    // When the screen set changes, re-enable everything if no output is left
    // active, and re-apply the lid rule (see scripts/monitor-guard.sh).
    // Disabling a monitor on purpose also lands here and must be left alone.
    Connections {
        target: Quickshell
        function onScreensChanged() {
            monitorReenableTimer.restart()
        }
    }

    Variants {
        id: barVariants
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: panel
                required property var modelData
                screen: modelData

                anchors { top: true; left: true; right: true }
                exclusiveZone: root.barVisible ? Theme.barHeight : 0
                implicitHeight: Theme.barHeight + 560

                color: "transparent"

                mask: Region {
                    Region { item: leftIsland }
                    Region { item: centerIsland }
                    Region { item: rightIsland }
                    Region { item: popupCard }
                }

                property var hyprMonitor: Hyprland.monitorFor(modelData)
                // Where the center notch sits on screen; the lock screen grows out of it
                readonly property rect notchRect: Qt.rect(centerIsland.x, barStrip.y + centerIsland.y, centerIsland.width, centerIsland.height)
                readonly property real notchRadius: centerIsland.cornerRadius

                // On-screen rect of this bar's clock, or null when none is showing
                function clockRect() {
                    for (const row of [leftRow, centerRow, rightRow]) {
                        const c = row.clock
                        if (!c.visible || c.width <= 0) continue
                        if (row === centerRow && centerIsland.mode !== "modules") return null
                        const p = c.mapToItem(null, 0, 0)
                        return Qt.rect(p.x, p.y, c.width, c.height)
                    }
                    return null
                }

                // ── Center notch modes ────────────────────────────────
                // Settings and the wallpaper picker only expand on the host
                // monitor; transient states (OSD, clipboard, notification)
                // show on every monitor.
                readonly property bool isHost: !!hyprMonitor && hyprMonitor.name === root.hostMonitor
                readonly property string panelMode: isHost && root.settingsOpen ? "settings"
                                                  : isHost && root.wallpaperPickerOpen ? "wallpaper"
                                                  : ""
                readonly property string centerMode: panelMode !== "" ? panelMode
                                                   : OsdState.active ? "osd"
                                                   : barStrip.clipboardActive ? "clipboard"
                                                   : barStrip.notifActive ? "notification"
                                                   : "modules"

                // ── Over fullscreen apps ──────────────────────────────
                // A fullscreen window covers the Top layer, so while the OSD,
                // settings or wallpaper picker shows, the bar moves to the
                // Overlay layer. On a monitor with a fullscreen window only the
                // center notch shows there: it drops in from above the screen
                // edge at full size and slides back up when done. Maximized
                // windows don't count; they leave the bar visible anyway.
                readonly property bool fullscreenHere: {
                    if (!hyprMonitor) return false
                    const here = Hyprland.toplevels.values.filter(t => t.wayland && t.monitor === hyprMonitor && t.workspace && t.workspace.active)
                    if (here.some(t => t.wayland.fullscreen)) return true
                    // Hyprland's own word, for a window without a usable handle
                    const ws = hyprMonitor.activeWorkspace
                    return !!ws && ws.hasFullscreen && !here.some(t => t.wayland.maximized)
                }
                function isOverlayMode(m) { return m === "osd" || m === "settings" || m === "wallpaper" }
                readonly property bool fsOverlay: fullscreenHere && isOverlayMode(centerMode)
                // The overlay mode to keep showing while the notch slides away
                property string heldMode: ""
                property string lastOverlayMode: ""
                onCenterModeChanged: if (isOverlayMode(centerMode)) lastOverlayMode = centerMode
                property bool overlayLayer: false
                // Not only when a fullscreen window is seen: then it's always on top
                readonly property bool wantsOverlay: isOverlayMode(centerMode)
                onWantsOverlayChanged: {
                    if (wantsOverlay) {
                        overlayDropTimer.stop()
                        heldMode = ""
                        overlayLayer = true
                    } else {
                        if (fullscreenHere) heldMode = lastOverlayMode
                        overlayDropTimer.restart()
                    }
                }
                // Outlasts the slide-out, then the bar drops back under the window
                Timer {
                    id: overlayDropTimer
                    interval: 300
                    onTriggered: { panel.overlayLayer = false; panel.heldMode = "" }
                }
                WlrLayershell.layer: overlayLayer ? WlrLayer.Overlay : WlrLayer.Top

                // Keyboard input goes to whichever large panel is open here.
                WlrLayershell.keyboardFocus: panelMode !== "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                // Clicking anywhere outside the notch closes the open panel.
                property bool grabReady: false
                onPanelModeChanged: {
                    grabReady = false
                    if (panelMode !== "") grabTimer.restart()
                }
                Timer { id: grabTimer; interval: 80; onTriggered: panel.grabReady = true }
                HyprlandFocusGrab {
                    // Clicking the on-screen keyboard is no reason to close either
                    windows: root.keyboardOpen ? [panel, keyboardWindow] : [panel]
                    active: panel.panelMode !== "" && panel.grabReady
                    onCleared: {
                        root.settingsOpen = false
                        root.wallpaperPickerOpen = false
                    }
                }

                // Playing with a controller keeps the screen on
                IdleInhibitor {
                    window: panel
                    enabled: Controllers.inUse && !root.sessionLocked
                }

                // Move the shared panels into this monitor's notch while it hosts.
                Binding { target: settingsWindow;  property: "parent"; value: settingsSlot;  when: panel.isHost }
                Binding { target: wallpaperPicker; property: "parent"; value: wallpaperSlot; when: panel.isHost }

                // ── Bar ───────────────────────────────────────────────
                // Up to three notches hang from the top edge: left, center
                // and right. Each only appears when it has visible modules.
                Item {
                    id: barStrip
                    anchors { left: parent.left; right: parent.right }
                    height: Theme.barHeight
                    y: root.barVisible ? 0 : -(Theme.barHeight + 12)
                    Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.20, 0.00, 0.00, 1.00, 1.0, 1.0] } }

                    property bool notifActive: false
                    property string notifApp: ""
                    property string notifSummary: ""
                    property int notifUrgency: 1

                    property bool clipboardActive: false

                    Timer {
                        id: notifTimer
                        interval: 5000
                        onTriggered: barStrip.notifActive = false
                    }

                    Timer {
                        id: clipboardTimer
                        interval: 2000
                        onTriggered: barStrip.clipboardActive = false
                    }

                    Connections {
                        target: Notifications
                        function onNewNotification(n) {
                            barStrip.notifApp = n.appName || ""
                            barStrip.notifSummary = n.summary || ""
                            barStrip.notifUrgency = n.urgency
                            barStrip.notifActive = true
                            notifTimer.restart()
                        }
                    }

                    Connections {
                        target: root
                        function onClipboardCopied() {
                            barStrip.clipboardActive = true
                            clipboardTimer.restart()
                        }
                    }

                    Island {
                        id: leftIsland
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.gapsOut + shoulder
                        contentWidth: leftRow.implicitWidth
                        suppressed: panel.centerMode === "wallpaper" || panel.fullscreenHere

                        BarRow {
                            id: leftRow
                            pos: "left"
                            screen: panel.modelData
                            monitor: panel.hyprMonitor
                            menuActive: root.settingsOpen
                            onMenuClicked: root.settingsOpen = !root.settingsOpen
                        }
                    }

                    Island {
                        id: centerIsland
                        anchors.horizontalCenter: parent.horizontalCenter
                        z: 1

                        readonly property string mode: panel.heldMode !== "" ? panel.heldMode : panel.centerMode

                        // Over a fullscreen window the notch waits above the screen
                        // edge and drops in for overlay modes. While it's out of
                        // sight it jumps straight to its new size, so it arrives
                        // already sized instead of growing on the way down.
                        readonly property bool fsHidden: panel.fullscreenHere && !panel.fsOverlay
                        // 0 = in place, 1 = fully above the screen edge. Scaled by the
                        // current height, so a resize while hidden stays out of sight.
                        property real hideP: fsHidden ? 1 : 0
                        Behavior on hideP {
                            enabled: panel.fullscreenHere
                            NumberAnimation {
                                duration: centerIsland.fsHidden ? 160 : 200
                                easing.type: centerIsland.fsHidden ? Easing.InCubic : Easing.OutCubic
                            }
                        }
                        y: -(height + 4) * hideP
                        instant: panel.fullscreenHere && hideP >= 1
                        readonly property int osdWidth: 260
                        readonly property real wallpaperWidth: Math.min(panel.width - 2 * (Theme.gapsOut + shoulder + padding), 1240)

                        contentWidth: mode === "settings"     ? settingsWindow.implicitWidth
                                    : mode === "wallpaper"    ? wallpaperWidth
                                    : mode === "osd"          ? osdWidth
                                    : mode === "clipboard"    ? clipboardRow.implicitWidth
                                    : mode === "notification" ? Math.min(Math.max(notifCard.implicitWidth, 220), 420)
                                    : centerRow.implicitWidth
                        contentHeight: mode === "settings"     ? settingsWindow.implicitHeight + 12
                                     : mode === "wallpaper"    ? wallpaperPicker.implicitHeight + 14
                                     : mode === "osd"          ? Theme.barHeight + 6
                                     : mode === "notification" ? 58
                                     : Theme.barHeight

                        NotchView {
                            current: centerIsland.mode === "modules"
                            width: centerRow.implicitWidth
                            height: Theme.barHeight
                            anchors.horizontalCenter: parent.horizontalCenter

                            BarRow {
                                id: centerRow
                                pos: "center"
                                screen: panel.modelData
                                monitor: panel.hyprMonitor
                                menuActive: root.settingsOpen
                                onMenuClicked: root.settingsOpen = !root.settingsOpen
                            }
                        }

                        // ── Notification banner ───────────────────────
                        NotchView {
                            current: centerIsland.mode === "notification"
                            anchors.fill: parent

                            Row {
                                id: notifCard
                                anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter; verticalCenterOffset: 2 }
                                width: Math.min(implicitWidth, 420)
                                spacing: 12

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 30; height: 30; radius: 15
                                    color: barStrip.notifUrgency === NotificationUrgency.Critical ? Theme.alpha(Theme.red, 0.2) : Theme.selected

                                    Icon {
                                        anchors.centerIn: parent
                                        name: "bell"
                                        size: 15
                                        color: barStrip.notifUrgency === NotificationUrgency.Critical ? Theme.red : Theme.text
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1

                                    Label {
                                        text: barStrip.notifApp || "Notification"
                                        color: Theme.subtext
                                        font.pixelSize: Theme.textXs
                                        font.weight: Font.Medium
                                        width: Math.min(implicitWidth, 370)
                                        elide: Text.ElideRight
                                    }

                                    Label {
                                        text: barStrip.notifSummary
                                        font.pixelSize: Theme.textSm + 1
                                        font.weight: Font.DemiBold
                                        width: Math.min(implicitWidth, 370)
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // ── Clipboard confirmation ────────────────────
                        NotchView {
                            current: centerIsland.mode === "clipboard"
                            anchors.fill: parent

                            Row {
                                id: clipboardRow
                                anchors.centerIn: parent
                                spacing: 6

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"
                                    size: Theme.barFontSize + 2
                                    color: Theme.green
                                }

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Copied"
                                    font.pixelSize: Theme.barFontSize
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        // ── Volume / brightness ───────────────────────
                        NotchView {
                            id: osdView
                            current: centerIsland.mode === "osd"
                            instant: true
                            // Laid out at its final size from the start; the growing
                            // notch reveals it instead of squeezing the level bar.
                            anchors.centerIn: parent
                            width: centerIsland.osdWidth
                            height: Theme.barHeight + 6

                            readonly property bool isVolume: OsdState.type === "volume"
                            // Volume can reach 150 %; the bar shows 0–100 % and turns red above.
                            readonly property real level: OsdState.muted ? 0
                                                        : isVolume ? Math.min(1, OsdState.value)
                                                        : OsdState.value

                            Icon {
                                id: osdIcon
                                anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
                                size: 16
                                name: !osdView.isVolume ? "brightness"
                                    : OsdState.muted || OsdState.value === 0 ? "volumeMute"
                                    : OsdState.value < 0.33 ? "volumeLow"
                                    : OsdState.value < 0.66 ? "volumeMedium"
                                    : "volumeHigh"
                                color: OsdState.muted ? Theme.subtext : Theme.text
                            }

                            Rectangle {
                                anchors {
                                    left: osdIcon.right; leftMargin: 12
                                    right: osdValue.left; rightMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }
                                height: 5
                                radius: 2.5
                                color: Theme.track

                                Rectangle {
                                    width: parent.width * osdView.level
                                    height: parent.height
                                    radius: parent.radius
                                    color: osdView.isVolume && OsdState.value > 1.0 ? Theme.red : Theme.text
                                    Behavior on width { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                                }
                            }

                            Label {
                                id: osdValue
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                width: 36
                                horizontalAlignment: Text.AlignRight
                                text: OsdState.muted ? "Off" : Math.round(OsdState.value * 100) + "%"
                                color: OsdState.muted ? Theme.subtext : Theme.text
                                font.pixelSize: Theme.textSm
                                font.weight: Font.Medium
                            }
                        }

                        // ── Settings ──────────────────────────────────
                        NotchView {
                            id: settingsSlot
                            current: centerIsland.mode === "settings"
                            anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                            width: settingsWindow.implicitWidth
                            height: settingsWindow.implicitHeight
                        }

                        // ── Wallpaper picker ──────────────────────────
                        NotchView {
                            id: wallpaperSlot
                            current: centerIsland.mode === "wallpaper"
                            anchors { top: parent.top; topMargin: 4; horizontalCenter: parent.horizontalCenter }
                            width: centerIsland.wallpaperWidth
                            height: wallpaperPicker.implicitHeight
                        }
                    }

                    Island {
                        id: rightIsland
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.gapsOut + shoulder
                        contentWidth: rightRow.implicitWidth
                        suppressed: panel.centerMode === "wallpaper" || panel.fullscreenHere

                        BarRow {
                            id: rightRow
                            pos: "right"
                            screen: panel.modelData
                            monitor: panel.hyprMonitor
                            menuActive: root.settingsOpen
                            onMenuClicked: root.settingsOpen = !root.settingsOpen
                        }
                    }
                }

                // ── Hover popup card ───────────────────────────────────
                Rectangle {
                    id: popupCard

                    readonly property int pad: 16
                    readonly property bool open: BarHover.activeModule !== "" && BarHover.activeScreen === panel.modelData && panel.panelMode === ""
                    readonly property var currentItem: activeLoader === 0 ? loaderA.item : loaderB.item

                    // Height follows the content of whichever loader is in front.
                    property real targetH: open && currentItem ? currentItem.implicitHeight + pad * 2 : 0
                    property real animH: 0
                    // A popup that animates its own height sets `resizing`;
                    // the card then tracks it frame by frame instead of easing after it.
                    Behavior on animH {
                        enabled: !(popupCard.currentItem && popupCard.currentItem.resizing)
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    onTargetHChanged: animH = targetH

                    // A popup can ask for a wider card with a `popupWidth` property
                    readonly property real targetW: currentItem && currentItem.popupWidth ? currentItem.popupWidth : 300

                    y: barStrip.y + Theme.barHeight + 8
                    // X: only animate when popup is already open (animH > 40)
                    // so first appearance snaps into position rather than sliding in.
                    // Placed by the final width, not the animating one, so x and
                    // width ease together as one motion instead of x chasing width.
                    x: Math.max(Theme.gapsOut, Math.min(parent.width - targetW - Theme.gapsOut, BarHover.anchorX - targetW / 2))
                    Behavior on x {
                        enabled: popupCard.animH > 40
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }

                    width: targetW
                    Behavior on width {
                        enabled: popupCard.animH > 40
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    height: animH
                    visible: animH > 0.5
                    opacity: open ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    radius: Theme.radiusLg
                    color: Theme.base
                    border.color: Theme.hairline
                    border.width: 1
                    clip: true

                    HoverHandler {
                        onHoveredChanged: hovered ? BarHover.keepAlive() : BarHover.startHide()
                    }

                    // Sliding popup content — two loaders alternate so old
                    // slides out while new slides in from the correct side.
                    property int  activeLoader: 0
                    property real prevAnchorX:  -1

                    Connections {
                        target: BarHover
                        function onPopupComponentChanged() {
                            if (BarHover.popupComponent === null) {
                                popupClearTimer.restart()
                                popupCard.prevAnchorX = -1
                                return
                            }
                            popupClearTimer.stop()

                            const hasHistory  = popupCard.prevAnchorX >= 0
                            const wasVisible  = popupCard.animH > 0
                            const shouldSlide = hasHistory && wasVisible
                            const goRight     = !hasHistory || BarHover.anchorX >= popupCard.prevAnchorX
                            popupCard.prevAnchorX = BarHover.anchorX
                            const m = popupCard.pad

                            const incoming = popupCard.activeLoader === 0 ? loaderB : loaderA
                            const outgoing = popupCard.activeLoader === 0 ? loaderA : loaderB
                            const inSlide  = popupCard.activeLoader === 0 ? loaderBslide : loaderAslide
                            const outSlide = popupCard.activeLoader === 0 ? loaderAslide : loaderBslide

                            incoming.sourceComponent = BarHover.popupComponent
                            // Slide by the wider of the old and new card, so the
                            // outgoing content clears the card whichever way it resizes.
                            const newW = incoming.item && incoming.item.popupWidth ? incoming.item.popupWidth : 300
                            const w = Math.max(popupCard.width, newW)
                            if (shouldSlide) {
                                inSlide.from = goRight ? w : -w
                                inSlide.to = m; inSlide.restart()
                                outSlide.from = m
                                outSlide.to = goRight ? -w : w; outSlide.restart()
                            } else {
                                incoming.x = m; outgoing.x = -w
                            }
                            popupCard.activeLoader = popupCard.activeLoader === 0 ? 1 : 0
                        }
                    }

                    // Keep content alive while the card collapses.
                    Timer {
                        id: popupClearTimer
                        interval: 220
                        onTriggered: {
                            loaderA.sourceComponent = null
                            loaderB.sourceComponent = null
                        }
                    }

                    Loader {
                        id: loaderA
                        // Shown while in front or sliding out
                        visible: popupCard.activeLoader === 0 || loaderAslide.running
                        x: parent.width; y: popupCard.pad
                        width: parent.width - popupCard.pad * 2
                        NumberAnimation on x {
                            id: loaderAslide
                            duration: 220; easing.type: Easing.OutCubic
                        }
                    }

                    Loader {
                        id: loaderB
                        visible: popupCard.activeLoader === 1 || loaderBslide.running
                        x: parent.width; y: popupCard.pad
                        width: parent.width - popupCard.pad * 2
                        NumberAnimation on x {
                            id: loaderBslide
                            duration: 220; easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }
}
