pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Docker containers grouped by compose stack (from scripts/docker-status.py),
// for the Docker bar module and Settings → Developer. Polls every 10 s while the
// module is on the bar, every 3 s while its popup or page is open.
Singleton {
    id: root

    readonly property bool enabled: Theme.showDocker !== "disabled"
    // Set by Settings → Developer, which polls even with the module off
    property bool pageOpen: false

    property bool available: false
    // [{ name, dir, containers: [{ id, name, service, image, state, status, health, ports }] }]
    // A stack with an empty name holds the containers not started by compose.
    property var stacks: []
    // Stack names / container ids with a start or stop in flight
    property var pending: []

    function running(s) { return s.containers.filter(c => c.state === "running").length }
    function unhealthy(s) { return s.containers.filter(c => c.health === "unhealthy").length }

    readonly property var composeStacks: stacks.filter(s => s.name !== "")
    readonly property var looseContainers: {
        const s = stacks.find(s => s.name === "")
        return s ? s.containers : []
    }
    readonly property int runningStacks: composeStacks.filter(s => running(s) > 0).length
    readonly property int runningContainers: stacks.reduce((n, s) => n + running(s), 0)
    // Stacks that are partly down or have an unhealthy container
    readonly property int degradedStacks: composeStacks.filter(s => {
        const r = running(s)
        return (r > 0 && r < s.containers.length) || unhealthy(s) > 0
    }).length

    function refresh() {
        proc.running = false
        proc.running = true
    }

    function isPending(key) { return pending.indexOf(key) >= 0 }

    // action: "start" | "stop" | "restart"
    function stackAction(name, action) { _run(name, ["docker", "compose", "-p", name, action]) }
    function containerAction(id, action) { _run(id, ["docker", action, id]) }

    function _run(key, cmd) {
        if (isPending(key)) return
        pending = pending.concat([key])
        const p = actionComp.createObject(root, { key: key, command: cmd })
        p.running = true
    }

    onEnabledChanged: refresh()

    Component {
        id: actionComp
        Process {
            property string key
            onExited: {
                root.pending = root.pending.filter(k => k !== key)
                root.refresh()
                destroy()
            }
        }
    }

    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/docker-status.py"]
        running: root.enabled
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.available = d.available
                    root.stacks = d.stacks
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: BarHover.activeModule === "docker" || root.pageOpen ? 3000 : 10000
        running: root.enabled || root.pageOpen
        repeat: true
        onTriggered: if (!proc.running) root.refresh()
    }
}
