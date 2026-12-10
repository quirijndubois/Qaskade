pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Docker containers grouped by compose stack (from scripts/docker-status.py),
// for the Docker bar module and Settings → Developer. Polls every 10 s while the
// module is on the bar, every 3 s while its popup or page is open. CPU and memory
// per container (docker-status.py --stats) are only polled while those are open.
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
    // Running containers' usage by container id: { cpu: %, mem: bytes }
    property var stats: ({})
    readonly property bool detailOpen: BarHover.activeModule === "docker" || pageOpen

    function running(s) { return s.containers.filter(c => c.state === "running").length }
    function unhealthy(s) { return s.containers.filter(c => c.health === "unhealthy").length }

    // "12% · 256M" summed over the given containers' stats, "" without any
    function usageText(containers) {
        let cpu = 0, mem = 0, any = false
        for (const c of containers) {
            const u = stats[c.id]
            if (!u) continue
            cpu += u.cpu
            mem += u.mem
            any = true
        }
        if (!any) return ""
        const mib = mem / 1048576
        return (cpu < 10 ? cpu.toFixed(1) : Math.round(cpu)) + "% · "
             + (mib < 1024 ? Math.round(mib) + "M" : (mib / 1024).toFixed(1) + "G")
    }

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

    function refreshStats() {
        if (!statsProc.running && runningContainers > 0) statsProc.running = true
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
    onDetailOpenChanged: if (detailOpen) refreshStats()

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

    Process {
        id: statsProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/docker-status.py", "--stats"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.stats = JSON.parse(this.text) } catch (e) {}
            }
        }
    }

    Timer {
        interval: BarHover.activeModule === "docker" || root.pageOpen ? 3000 : 10000
        running: root.enabled || root.pageOpen
        repeat: true
        onTriggered: {
            if (!proc.running) root.refresh()
            if (root.detailOpen) root.refreshStats()
        }
    }
}
