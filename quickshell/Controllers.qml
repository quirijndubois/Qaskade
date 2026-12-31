pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Game controllers, read by scripts/gamepad.py: buttons to navigate the open
// panel, battery levels (BlueZ doesn't have them), and whether one is in use.
Singleton {
    id: root

    // [{ name, mac, battery, charging, xbox }]; battery is -1 when unknown
    property var pads: []
    // Right stick, -1 to 1 each way, while the on-screen keyboard is open
    property real stickX: 0
    property real stickY: 0
    // Set by shell.qml: a panel is open, so presses are for the shell, not a game
    property bool panelOpen: false
    // The same for the on-screen keyboard, which can be open along with a panel
    property bool keyboardOpen: false
    // The controller guide is showing: buttons only report themselves, below
    property bool guideOpen: false
    property var held: []               // "south", "l1", "ps", "leftStick", …
    property var leftStick: [0, 0]
    property var rightStick: [0, 0]
    signal buttonDown(string name)

    // What the buttons are called on the first controller
    readonly property var names: Object.assign({ up: "↑", down: "↓", left: "←", right: "→", leftStick: "L", rightStick: "R", dpad: "✚" },
        pads.length > 0 && pads[0].xbox === true
        ? { south: "A", east: "B", west: "X", north: "Y", l1: "LB", r1: "RB", l2: "LT", r2: "RT", l3: "LS", r3: "RS", select: "View", start: "Menu", ps: "Xbox" }
        : { south: "✕", east: "○", west: "□", north: "△", l1: "L1", r1: "R1", l2: "L2", r2: "R2", l3: "L3", r3: "R3", select: "Share", start: "Options", ps: "PS" })

    // Buttons that unlock the lock screen (hashed, in scripts/gamepad.py): how
    // many there are, 0 for none, and which ones can be used
    property int comboLength: 0
    readonly property var comboButtons: ["up", "down", "left", "right", "south", "east", "west", "north", "l1", "r1", "l2", "r2", "l3", "r3"]
    // The lock screen is waiting for them: buttons only report themselves then too
    property bool lockOpen: false
    signal comboChecked(bool right)
    function setCombo(buttons) { if (proc.running) proc.write(["combo"].concat(buttons).join(" ") + "\n") }
    function checkCombo(buttons) { if (proc.running) proc.write(["check"].concat(buttons).join(" ") + "\n") }

    // Input within the last minute; keeps the screen on, as a controller
    // doesn't count as activity to Hyprland
    readonly property bool inUse: useTimer.running

    // "up", "accept", "guide", …; see BUTTONS in scripts/gamepad.py
    // `repeat`: the button is being held
    signal pressed(string key, bool repeat)
    // The same while PS / Xbox is held, plus "stickUp"…, "top", "leftStick", "rightStick" and "close"
    signal chord(string key)

    // Battery level of a Bluetooth device that is a controller, else -1
    function battery(dev) {
        const p = dev ? pads.find(p => p.mac !== "" && p.mac === dev.address.toUpperCase()) : null
        return p ? p.battery : -1
    }

    // Types a key (a Linux name like KEY_A) into whatever has the keyboard focus
    // mods: any of "shift", "ctrl", "alt", "super"
    function typeKey(name, mods) {
        if (proc.running) proc.write(["key", name].concat(mods).join(" ") + "\n")
    }

    onPanelOpenChanged: _sendOpen()
    onKeyboardOpenChanged: _sendOpen()
    onGuideOpenChanged: _sendOpen()
    onLockOpenChanged: _sendOpen()
    function _sendOpen() { if (proc.running) proc.write("open " + (lockOpen ? 3 : keyboardOpen ? 2 : guideOpen ? 3 : panelOpen ? 1 : 0) + "\n") }

    Timer { id: useTimer; interval: 60000 }

    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/gamepad.py"]
        running: true
        stdinEnabled: true
        onStarted: root._sendOpen()
        stdout: SplitParser {
            onRead: line => {
                let m
                try { m = JSON.parse(line) } catch (e) { return }
                if (m.pads) root.pads = m.pads
                else if (m.active) useTimer.restart()
                else if (m.combo !== undefined) root.comboLength = m.combo
                else if (m.unlock !== undefined) root.comboChecked(m.unlock)
                else if (m.key) root.pressed(m.key, m.repeat === true)
                else if (m.chord) root.chord(m.chord)
                else if (m.held) {
                    const before = root.held
                    root.leftStick = m.left
                    root.rightStick = m.right
                    root.held = m.held
                    for (const b of m.held) if (!before.includes(b)) root.buttonDown(b)
                }
                else if (m.stick) { root.stickX = m.stick[0]; root.stickY = m.stick[1] }
            }
        }
        onExited: code => {
            root.pads = []
            root.held = []
            root.stickX = 0
            root.stickY = 0
            // 3: python-evdev isn't installed
            if (code !== 3) restartTimer.start()
        }
    }
    Timer { id: restartTimer; interval: 5000; onTriggered: proc.running = true }

    // Same 15% warning shell.qml gives BlueZ-reported batteries.
    readonly property var lowPad: pads.find(p => p.battery >= 0 && p.battery <= 15 && !p.charging) ?? null
    readonly property string lowName: lowPad ? lowPad.name : ""
    onLowNameChanged: if (lowPad) Quickshell.execDetached(["notify-send", "-a", "Controller", "-i", "battery-caution",
        lowPad.name + " battery low", lowPad.battery + "% remaining"])
}
