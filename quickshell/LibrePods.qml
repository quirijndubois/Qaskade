pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Per-pod AirPods battery from librepods (read from its tray tooltip by
// scripts/librepods-battery.sh). Levels are 0–100, or -1 when unknown:
// librepods reports 0 for a pod or case it hasn't heard from.
Singleton {
    id: root

    property int left: -1
    property int right: -1
    property int caseLevel: -1
    property int headset: -1    // AirPods Max

    readonly property bool available: left >= 0 || right >= 0 || headset >= 0
    // Lowest earbud level, for warnings and compact displays.
    readonly property int lowest: headset >= 0 ? headset
                                : left >= 0 && right >= 0 ? Math.min(left, right)
                                : Math.max(left, right)

    // librepods only handles Apple / Beats headphones, and one pair at a time.
    function matches(dev) {
        return available && !!dev && dev.connected && /airpods|beats/i.test(dev.name)
    }

    // [{ label, level }] for each part with a reading.
    readonly property var parts: {
        const p = []
        if (headset >= 0) p.push({ label: "Headphones", level: headset })
        if (left >= 0) p.push({ label: "Left", level: left })
        if (right >= 0) p.push({ label: "Right", level: right })
        if (caseLevel >= 0) p.push({ label: "Case", level: caseLevel })
        return p
    }

    // Compact form for list rows: "L 26% · R 27% · C 40%", or "70%" for AirPods Max.
    readonly property string summary: headset >= 0 ? headset + "%"
        : parts.map(p => p.label[0] + " " + p.level + "%").join(" · ")

    function refresh() { proc.running = false; proc.running = true }

    function _level(text, key) {
        const m = text.match(new RegExp(key + ":\\s*(\\d+)%"))
        const v = m ? parseInt(m[1]) : 0
        return v > 0 ? v : -1
    }

    Process {
        id: proc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/scripts/librepods-battery.sh"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const t = this.text.trim()
                root.left = root._level(t, "Left")
                root.right = root._level(t, "Right")
                root.caseLevel = root._level(t, "Case")
                root.headset = root._level(t, "Headset")
            }
        }
    }

    Timer {
        interval: 20000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    // Same 15% warning shell.qml gives BlueZ-reported batteries.
    readonly property bool low: available && lowest >= 0 && lowest <= 15
    onLowChanged: if (low) Quickshell.execDetached(["notify-send", "-a", "Bluetooth", "-i", "battery-caution",
        "AirPods battery low", lowest + "% remaining"])
}
