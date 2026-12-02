pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Git state of every repo under ~/dev (from scripts/git-status.py), for the
// Git bar module and Settings → Developer. Local state is re-read every 30 s; remotes are fetched every
// 10 min or on demand. Only polls while the module is on the bar or a page is open.
Singleton {
    id: root

    readonly property bool enabled: Theme.showGit !== "disabled"
    // Set by Settings → Developer, which poll even with the module off
    property bool pageOpen: false

    // [{ name, path, branch, upstream, ahead, behind, changed, untracked, error }]
    property var repos: []
    // Repo names switched off in Settings → Developer → Choose repositories
    property var hidden: []
    property bool fetching: false
    property var lastFetch: null

    function needsAttention(r) {
        return r.changed > 0 || r.untracked > 0 || r.ahead > 0 || r.behind > 0
    }

    // Shown repos, the ones needing attention first
    readonly property var shown: repos.filter(r => hidden.indexOf(r.name) < 0)
        .sort((a, b) => (needsAttention(b) - needsAttention(a)) || a.name.localeCompare(b.name))
    readonly property int attentionCount: shown.filter(r => needsAttention(r)).length
    readonly property int behindCount: shown.filter(r => r.behind > 0).length

    // Also called by the settings page, so it runs with the module off too
    function refresh() {
        if (fetching) return
        statusProc.running = false
        statusProc.running = true
    }

    function fetch() {
        if (fetching) return
        statusProc.running = false
        fetching = true
        fetchProc.running = true
    }

    function setHidden(name, hide) {
        const h = hidden.filter(n => n !== name)
        if (hide) h.push(name)
        hidden = h
        Theme.saveToFile(saveHiddenProc, "git-hidden-repos", h.join("\n"))
    }

    function openTerminal(r) {
        Quickshell.execDetached(["kitty", "--directory", r.path])
    }

    function _parse(text) {
        try { root.repos = JSON.parse(text) } catch (e) {}
    }

    onEnabledChanged: if (enabled) fetch()

    Process {
        id: statusProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/git-status.py"]
        stdout: StdioCollector { onStreamFinished: root._parse(this.text) }
    }

    Process {
        id: fetchProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/git-status.py", "--fetch"]
        stdout: StdioCollector { onStreamFinished: root._parse(this.text) }
        onExited: {
            root.fetching = false
            root.lastFetch = new Date()
        }
    }

    Process { id: saveHiddenProc }

    Process {
        command: ["sh", "-c", "cat $HOME/.config/quickshell/git-hidden-repos 2>/dev/null"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.hidden = this.text.split("\n").filter(n => n.length > 0)
                if (root.enabled) root.fetch()
            }
        }
    }

    Timer {
        interval: 30000
        running: root.enabled || root.pageOpen
        repeat: true
        onTriggered: root.refresh()
    }

    Timer {
        interval: 600000
        running: root.enabled
        repeat: true
        onTriggered: root.fetch()
    }
}
