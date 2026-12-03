pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Claude subscription usage limits (from scripts/claude-usage.py), for the
// Claude bar module. Re-reads every minute; the script itself only asks the
// API every 5 min and otherwise returns what it, or the status line, saved.
Singleton {
    id: root

    readonly property bool enabled: Theme.showClaude !== "disabled"

    // "api" | "statusline" | "" (nothing known yet)
    property string source: ""
    property string plan: ""
    property date updated: new Date(0)
    // [{ id, label, pct, resets_at }], resets_at in epoch seconds (0 = unknown)
    property var limits: []

    readonly property var session: limits.find(l => l.id === "five_hour") || null
    readonly property real maxPct: limits.reduce((m, l) => Math.max(m, l.pct), 0)

    function refresh(force) {
        proc.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/claude-usage.py"]
            .concat(force ? ["--force"] : [])
        proc.running = false
        proc.running = true
    }

    onEnabledChanged: if (enabled) refresh(false)

    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/claude-usage.py"]
        running: root.enabled
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.source = d.source
                    root.plan = d.plan || ""
                    root.updated = new Date(d.updated * 1000)
                    root.limits = d.limits
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 60000
        running: root.enabled
        repeat: true
        onTriggered: if (!proc.running) root.refresh(false)
    }
}
