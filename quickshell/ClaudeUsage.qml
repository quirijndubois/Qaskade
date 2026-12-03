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
    // Set by Settings → Developer, which polls even with the module off
    property bool pageOpen: false

    // "api" | "statusline" | "" (nothing known yet)
    property string source: ""
    property string plan: ""
    property date updated: new Date(0)
    // [{ id, label, pct, resets_at }], resets_at in epoch seconds (0 = unknown)
    property var limits: []

    readonly property var session: limits.find(l => l.id === "five_hour") || null
    readonly property real maxPct: limits.reduce((m, l) => Math.max(m, l.pct), 0)

    // Yellow from 70%, red from 90%
    function severity(pct) {
        return pct >= 90 ? Theme.red : pct >= 70 ? Theme.yellow : Theme.text
    }

    function ago(d) {
        if (d.getTime() === 0) return "never"
        const m = Math.floor((Date.now() - d.getTime()) / 60000)
        return m < 1 ? "just now" : m < 60 ? m + " min ago" : Math.floor(m / 60) + " h ago"
    }

    function resetsIn(epoch) {
        if (!epoch) return ""
        const m = Math.max(0, Math.round((epoch * 1000 - Date.now()) / 60000))
        if (m < 60) return "resets in " + m + " min"
        if (m < 24 * 60) return "resets in " + Math.floor(m / 60) + " h " + (m % 60) + " min"
        return "resets " + Qt.formatDateTime(new Date(epoch * 1000), "ddd HH:mm")
    }

    function refresh(force) {
        proc.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/claude-usage.py"]
            .concat(force ? ["--force"] : [])
        proc.running = false
        proc.running = true
    }

    onEnabledChanged: if (enabled) refresh(false)
    onPageOpenChanged: if (pageOpen) refresh(false)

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
        running: root.enabled || root.pageOpen
        repeat: true
        onTriggered: if (!proc.running) root.refresh(false)
    }
}
