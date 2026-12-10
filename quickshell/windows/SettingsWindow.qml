import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.Notifications
import QtQuick
import "../"
import "../components"

// The settings overlay. Not a window of its own: shell.qml moves this item
// into the center notch of the focused monitor, which expands to fit it.
Item {
    id: root
    implicitWidth: 560
    // Grows and shrinks with the current page's content; longer lists scroll.
    readonly property int minHeight: 220
    readonly property int maxHeight: 480
    implicitHeight: Math.round(Math.min(maxHeight, Math.max(minHeight, keyNav.pageHeight)))

    // Driven by shell.qml; replaces window visibility.
    property bool open: false
    signal closeRequested()

    property string page: "main"
    property string activeSubPage: "system"
    property var navStack: []
    property string _pendingPage: "main"
    property int selectedIndex: 0
    property string searchQuery: ""
    property int selectedSearchIndex: 0
    property var wallpaperFiles: []
    property string homeDir: ""
    property bool isPathMode: searchQuery.length > 0 && (searchQuery[0] === "/" || searchQuery.startsWith("~/"))
    property string pathExpanded: (searchQuery.startsWith("~/") && homeDir) ? homeDir + searchQuery.substring(1) : searchQuery
    property string pathDir: {
        if (!isPathMode) return ""
        const i = pathExpanded.lastIndexOf("/")
        return pathExpanded.substring(0, i + 1)
    }
    property string pathFilter: {
        if (!isPathMode) return ""
        const i = pathExpanded.lastIndexOf("/")
        return pathExpanded.substring(i + 1).toLowerCase()
    }
    property var fileEntries: []
    onPathDirChanged: {
        root.fileEntries = []
        if (root.pathDir) {
            lsProc.command = ["ls", "-1p", "--color=never", "--", root.pathDir]
            lsProc.running = false
            lsProc.running = true
        }
    }
    property var appsList: []
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter ? btAdapter.enabled : false
    readonly property bool btScanning: btAdapter ? btAdapter.discovering : false
    // Known devices sorted by name, then unnamed-filtered nearby ones in the
    // order they were found, so rows don't jump around while scanning.
    readonly property var btPaired: btAdapter
        ? btAdapter.devices.values.filter(d => d.paired || d.connected).sort((a, b) => a.name.localeCompare(b.name))
        : []
    readonly property var btNearby: btAdapter
        ? btAdapter.devices.values.filter(d => !d.paired && !d.connected && d.deviceName !== "")
        : []
    readonly property var btItems: {
        if (!root.btAdapter) return []
        const items = [{ type: "bt_power", label: "Bluetooth" }]
        if (!root.btEnabled) return items
        items.push({ type: "bt_scan", label: "Search for devices" })
        items.push({ type: "bt_discoverable", label: "Visible to nearby devices" })
        if (root.btPaired.length > 0) {
            items.push({ type: "section", label: "My devices" })
            for (const d of root.btPaired) items.push({ type: "bt_device", dev: d })
        }
        if (root.btNearby.length > 0) {
            items.push({ type: "section", label: "Nearby" })
            for (const d of root.btNearby) items.push({ type: "bt_device", dev: d })
        }
        return items
    }
    // Device being paired from this page; paired devices get trusted and connected.
    property var btPairingDev: null
    property string btError: ""
    // Discovery runs while the page is open and stops when it closes, unless
    // something else had already started it.
    readonly property bool _btPageActive: open && (page === "bluetooth" || page === "bt_device") && btEnabled
    // Device shown on the detail page, plus PipeWire's view of it.
    property var btDetailDev: null
    property var btCards: ({})
    readonly property string _btDetailMac: btDetailDev ? btDetailDev.address.replace(/:/g, "_") : ""
    readonly property var btDetailCard: btCards["bluez_card." + _btDetailMac] ?? null
    readonly property var btDetailSink: _btDetailMac
        ? Pipewire.nodes.values.find(n => n.isSink && !n.isStream && n.name.includes(_btDetailMac)) ?? null
        : null
    readonly property var btDetailItems: {
        const d = root.btDetailDev
        if (!d) return []
        const items = [{ type: "btd_connect" }]
        // A "section" so keyboard navigation skips over it.
        const battery = LibrePods.matches(d) ? LibrePods.parts
                      : d.connected && d.batteryAvailable ? [{ label: "Battery", level: Math.round(d.battery * 100) }]
                      : []
        if (battery.length > 0) items.push({ type: "section", label: "Battery", battery })
        if (d.connected && root.btDetailSink) items.push({ type: "btd_output", label: "Use as audio output" })
        if (d.connected && root.btDetailCard && root.btDetailCard.profiles.length > 0) {
            items.push({ type: "section", label: "Audio profile" })
            for (const p of root.btDetailCard.profiles) items.push({ type: "btd_profile", profile: p })
        }
        items.push({ type: "section", label: "Device" })
        items.push({ type: "btd_trusted", label: "Connect automatically" })
        items.push({ type: "btd_blocked", label: "Block" })
        items.push({ type: "btd_forget", label: "Forget device" })
        return items
    }
    property bool _btOwnsScan: false

    // Pages below another page. Back walks up through them, and opening one
    // straight from search or IPC puts its parents on the nav stack.
    readonly property var pageParents: ({ wifi: "connections", bluetooth: "connections", vpn: "connections", bt_device: "bluetooth", vpn_country: "vpn",
                                          git: "developer", docker: "developer", claude: "developer", git_repos: "git" })
    // Connections and Developer only lead to their sub-pages
    readonly property var hubChildren: ({ connections: ["wifi", "bluetooth", "vpn"], developer: ["git", "docker", "claude"] })
    readonly property bool isHubPage: page === "connections" || page === "developer"
    // The hub the shown page belongs to, so it stays drawn while a sub-page slides in
    readonly property string hubPage: {
        let p = activeSubPage
        while (p && !hubChildren[p]) p = pageParents[p]
        return p || ""
    }
    readonly property var hubItems: hubPage === "connections" ? [
        { page: "wifi", label: "Wi-Fi", icon: "wifi",
          sub: root.wifiNetworks.find(n => n.inUse)?.ssid ?? (root.wifiScanning ? "Scanning…" : "Not connected") },
        { page: "bluetooth", label: "Bluetooth", icon: root.btEnabled ? "bluetooth" : "bluetoothOff",
          sub: !root.btAdapter ? "No adapter" : !root.btEnabled ? "Off"
             : root.btPaired.filter(d => d.connected).length + " connected" },
        { page: "vpn", label: "VPN", icon: ProtonVpn.connected ? "shieldLock" : "vpn",
          sub: !ProtonVpn.installed ? "protonvpn not installed"
             : ProtonVpn.busy === "connect" ? "Connecting…"
             : ProtonVpn.connected ? ProtonVpn.server + " · " + ProtonVpn.location
             : ProtonVpn.loaded && !ProtonVpn.signedIn ? "Not signed in" : "Disconnected" }
    ] : hubPage === "developer" ? [
        { page: "git", label: "Git", icon: "git",
          sub: GitRepos.attentionCount === 0 ? "All repos clean" : GitRepos.attentionCount + " repos need attention" },
        { page: "docker", label: "Docker", icon: "docker",
          sub: !DockerStatus.available ? "Docker daemon not reachable"
             : DockerStatus.runningStacks + " of " + DockerStatus.composeStacks.length + " stacks up" },
        { page: "claude", label: "Claude usage", icon: "claude",
          sub: ClaudeUsage.session ? "Session " + Math.round(ClaudeUsage.session.pct) + "% used" : "No usage data yet" }
    ] : []

    // The Wi-Fi, Bluetooth and VPN pages share one list; connSection says which it shows
    property string connSection: "wifi"
    readonly property bool isConnPage: page === "wifi" || page === "bluetooth" || page === "vpn"
    readonly property var connItems: {
        if (root.connSection === "bluetooth")
            return root.btAdapter ? root.btItems : [{ type: "section", note: true, label: "No Bluetooth adapter" }]
        if (root.connSection === "vpn")
            return root.vpnItems
        if (root.wifiNetworks.length === 0)
            return [{ type: "section", note: true, label: root.wifiScanning ? "Scanning…" : "No networks found" }]
        return root.wifiNetworks.map(n => ({ type: "wifi", net: n }))
    }
    // Keeps the selection on the same network / device when the list is rebuilt;
    // empty while the selection is on the first row, so it stays at the top.
    property string _connSelectedKey: ""
    function _connKey(item) {
        if (!item) return ""
        return item.net ? "wifi:" + item.net.ssid : item.dev ? "bt:" + item.dev.address
             : item.code ? "vpn:" + item.code : item.type
    }
    property var wifiNetworks: []
    property bool wifiScanning: false
    property bool wifiPasswordMode: false
    property string wifiPasswordInput: ""
    property var wifiPendingNetwork: null
    property string wifiError: ""

    // Proton VPN. Signing in takes the username and password here, then
    // ProtonVpn runs `protonvpn signin` and reports which second factor it
    // asks for (ProtonVpn.signinStage), which the same prompt then takes.
    readonly property var vpnItems: {
        if (!ProtonVpn.installed)
            return [{ type: "section", note: true, label: "The protonvpn CLI is not installed" }]
        if (!ProtonVpn.loaded)
            return [{ type: "section", note: true, label: "Checking…" }]
        if (!ProtonVpn.signedIn)
            return [{ type: "vpn_signin", label: "Sign in to Proton VPN" }]
        const items = [{ type: "vpn_toggle", label: "Proton VPN" }]
        items.push({ type: "section", label: "Countries" })
        if (ProtonVpn.countries.length === 0)
            items.push({ type: "section", note: true, label: "Loading countries…" })
        for (const c of ProtonVpn.countries) items.push({ type: "vpn_country", code: c.code, name: c.name })
        items.push({ type: "section", label: "Account" })
        items.push({ type: "vpn_signout", label: "Sign out" })
        return items
    }
    // Country page: "Fastest in …", then its servers best score first
    property var vpnDetailCountry: null     // { code, name }
    readonly property var vpnServerItems: {
        const c = root.vpnDetailCountry
        if (!c) return []
        const items = [{ type: "vpns_fastest" }, { type: "section", label: "Servers" }]
        const servers = ProtonVpn.serversCountry === c.code ? ProtonVpn.servers : []
        if (servers.length === 0)
            items.push({ type: "section", note: true, label: ProtonVpn.serversLoading ? "Loading servers…" : "No servers found" })
        for (const sv of servers) items.push({ type: "vpns_server", s: sv })
        return items
    }
    // Country code of the server in use ("NL" for NL#12, "NL" for IS-NL#1)
    readonly property string vpnCountry: ProtonVpn.connected ? ProtonVpn.server.split("#")[0].split("-").pop() : ""
    property string vpnFormStep: ""     // "username" | "password" while typing credentials
    property string vpnUsername: ""
    property string vpnInput: ""
    // "username" | "password" | "working" | "code" | "pin" | "touch" | "insert", or "" for the list
    readonly property string vpnPromptStage: ProtonVpn.signingIn ? ProtonVpn.signinStage : vpnFormStep
    readonly property bool vpnPromptMode: page === "vpn" && vpnPromptStage !== ""
    readonly property bool vpnPromptTakesText: ["username", "password", "code", "pin"].includes(vpnPromptStage)
    property string currentLayout: "dwindle"
    property string monitorName: ""
    property string wallpapersDir: homeDir ? homeDir + "/wallpapers/" : ""
    property var systemMonitors: []
    property real mouseSensitivity: 0.0
    property bool mouseNaturalScroll: false
    property real mouseScrollFactor: 1.0
    property bool hasTouchpad: false
    property bool naturalScroll: true
    property real scrollFactor: 0.4
    property bool blurEnabled: true
    // Both are needed before user-settings.lua may be rewritten, or it would
    // be filled with defaults instead of the live values.
    property bool _sysOptionsLoaded: false
    property bool _sysMonitorsLoaded: false
    property bool _sysRulesLoaded: false
    // hl.monitor lines for outputs that aren't connected right now, kept as-is
    property var _foreignMonitorLines: []
    property int selectedMonitorIdx: 0
    property var workspaceRules: []
    property bool vimSearchMode: false
    property bool immediateSearch: false
    property var wallpaperTags: {}
    property string wpTagHints:      ""
    property int    wpMinCat:        1
    property bool   wpTagging:       false
    property bool   wpHintsEditMode: false
    property string wpHintsInput:    ""
    property int    wpTagged:        0
    property int    wpTotal:         0
    property bool   wpGenThumb:      false
    property bool   wpOllamaOk:      false
    property var    wpOllamaModels:  []
    property string wpVisionModel:   "moondream"
    property int    wpVisionModelIdx: 0
    property string wpTextModel:     "qwen2.5-coder:7b"
    property int    wpTextModelIdx:  0


    property var systemSettingItems: {
        const items = []
        const multi = root.systemMonitors.length > 1
        items.push({ type: "section", label: "Appearance" })
        const palette = root.paletteOptions.find(p => p.id === Theme.name)
        items.push({ type: "nav", id: "palette", label: "Color palette", sub: palette ? palette.label : "Custom", page: "palette" })
        items.push({ type: "nav", id: "bar", label: "Bar layout", page: "bar" })
        items.push({ type: "nav", id: "wallpapers", label: "Wallpaper tags", page: "wallpapers" })
        items.push({ type: "section", label: "Displays" })
        for (const m of root.systemMonitors) {
            const mode = m.enabled
                ? m.width + " × " + m.height + " @ " + Math.round(m.refreshRate) + " Hz"
                : "Off"
            items.push({ type: "scale", id: "scale:" + m.name,
                         label: multi ? m.desc + " (" + m.name + ")" : "Display scale",
                         sub: multi ? mode : m.desc + " · " + mode, monitor: m })
            if (multi)
                items.push({ type: "monitor_toggle", id: "enable:" + m.name, label: "Use " + m.name, monitor: m })
        }
        if (multi)
            items.push({ type: "nav", id: "arrangement", label: "Arrangement & workspaces", page: "monitor_layout" })
        items.push({ type: "section", label: "Mouse" })
        items.push({ type: "sensitivity",        id: "sensitivity",  label: "Pointer speed" })
        items.push({ type: "mouse_natural",      id: "mouse_natural", label: "Natural scrolling" })
        items.push({ type: "mouse_scroll",       id: "mouse_scroll", label: "Scroll speed" })
        if (root.hasTouchpad) {
            items.push({ type: "section", label: "Touchpad" })
            items.push({ type: "natural_scroll", id: "tp_natural", label: "Natural scrolling", sub: "Touchpad" })
            items.push({ type: "scroll_factor",  id: "tp_scroll",  label: "Scroll speed",      sub: "Touchpad" })
        }
        items.push({ type: "section", label: "Windows" })
        const layout = root.layoutOptions.find(l => l.id === root.currentLayout)
        items.push({ type: "nav", id: "layout", label: "Tiling layout", sub: layout ? layout.label : root.currentLayout, page: "layout" })
        items.push({ type: "blur_toggle", id: "blur", label: "Blur", sub: "Background blur behind translucent windows" })
        items.push({ type: "section", label: "Shell" })
        items.push({ type: "font_size", id: "font_size", label: "Bar text size" })
        items.push({ type: "vim_binds", id: "vim", label: "Vim keys", sub: "hjkl to navigate this menu" })
        return items
    }

    property string _pendingSystemId: ""

    onSystemSettingItemsChanged: {
        if (root.page === "system" && root._pendingSystemId !== "") {
            const idx = root.systemSettingItems.findIndex(s => s.id === _pendingSystemId)
            if (idx >= 0) {
                root.selectedIndex = idx
                Qt.callLater(() => sysListView.positionViewAtIndex(idx, ListView.Contain))
            }
            root._pendingSystemId = ""
        }
    }

    onPageChanged: {
        if (page !== "system") root._pendingSystemId = ""
        if (page !== "main") activeSubPage = page
        if (page === "wifi" || page === "bluetooth" || page === "vpn") { root._connSelectedKey = ""; root.connSection = page }
        if (page !== "vpn") root.vpnResetPrompt()
        if (page === "git" || page === "docker" || page === "claude") root.devSection = page
        if (page === "bluetooth" || page === "bt_device") LibrePods.refresh()
        if (page === "bt_device") btCardsProc.refresh()
        else root.btError = ""
        if (page === "connections" || page === "wifi") { root.wifiScanning = true; wifiListProc.running = true }
        if (page !== "wifi") { root.wifiPasswordMode = false; root.wifiPasswordInput = ""; root.wifiPendingNetwork = null; root.wifiError = "" }
        if (page === "layout") layoutQueryProc.running = true
        if (page === "clipboard") { clipDaemonProc.running = true; clipListProc.running = true }
        if (page === "wallpapers") { loadWpConfigProc.running = false; loadWpConfigProc.running = true }
        if (page !== "wallpapers") { root.wpHintsEditMode = false; root.wpHintsInput = "" }
        if (page === "monitor_layout") {
            root.selectedMonitorIdx = 0
            wsRulesProc.running = false
            wsRulesProc.running = true
        }
        if (page === "system") {
            sysMonitorsProc.running = false
            sysMonitorsProc.running = true
            sysSensProc.running = false
            sysSensProc.running = true
        }
    }

    onSearchQueryChanged: {
        selectedSearchIndex = 0
        const code = _vpnSearchCountry
        if (code.length === 2 && ProtonVpn.signedIn && ProtonVpn.serversCountry !== code) ProtonVpn.loadServers(code)
    }
    // Country code of a "nl#12" / "is-nl#1" style search, else ""
    readonly property string _vpnSearchCountry: {
        const hash = searchQuery.indexOf("#")
        return hash > 0 ? searchQuery.slice(0, hash).toUpperCase().split("-").pop() : ""
    }

    function fuzzyScore(query, str) {
        query = query.toLowerCase()
        str = str.toLowerCase()
        if (str === query) return 100
        if (str.startsWith(query)) return 50
        let qi = 0
        for (let i = 0; i < str.length && qi < query.length; i++) {
            if (str[i] === query[qi]) qi++
        }
        return qi === query.length ? 10 : 0
    }

    function cleanExec(exec) {
        return exec.replace(/\s*%[a-zA-Z]/g, "").replace(/\s+/g, " ").trim()
    }

    function resolveIcon(icon) {
        if (!icon) return ""
        if (icon.startsWith("/")) return "file://" + icon
        return Quickshell.iconPath(icon, true)
    }

    property var searchResults: {
        if (!searchQuery) return []
        if (isPathMode) {
            const entries = fileEntries
            const f = pathFilter
            if (!f) return entries.map(e => ({ type: "file", label: e.name + (e.isDir ? "/" : ""), name: e.name, isDir: e.isDir, path: e.path }))
            return entries
                .filter(e => e.name.toLowerCase().includes(f))
                .map(e => ({ type: "file", label: e.name + (e.isDir ? "/" : ""), name: e.name, isDir: e.isDir, path: e.path,
                              score: e.name.toLowerCase().startsWith(f) ? 50 : 10 }))
                .sort((a, b) => (b.score || 0) - (a.score || 0))
        }
        const results = []
        for (const m of mainItems.concat(root.searchOnlyPages)) {
            const s = Math.max(root.fuzzyScore(searchQuery, m.label), root.fuzzyScore(searchQuery, m.id))
            if (s > 0) results.push({ score: s, type: "menu", label: m.label, id: m.id, icon: m.icon, parent: m.parent || "" })
        }
        for (const f of wallpaperFiles) {
            const name = f.replace(/\.[^.]+$/, "")
            let s = root.fuzzyScore(searchQuery, name)
            for (const tag of (root.wallpaperTags[f] || []))
                s = Math.max(s, root.fuzzyScore(searchQuery, tag))
            if (s > 0) results.push({ score: s, type: "wallpaper", label: name, file: f })
        }
        for (const p of paletteOptions) {
            if (p.type === "section") continue
            const s = Math.max(root.fuzzyScore(searchQuery, p.label), root.fuzzyScore(searchQuery, p.id))
            if (s > 0) results.push({ score: s, type: "palette", label: p.label, id: p.id, swatches: p.swatches })
        }
        for (const a of appsList) {
            const s = root.fuzzyScore(searchQuery, a.name)
            if (s > 0) results.push({ score: s, type: "app", label: a.name, exec: a.exec, icon: a.icon, terminal: a.terminal })
        }
        for (const d of btPaired.concat(btNearby)) {
            const s = root.fuzzyScore(searchQuery, d.name)
            if (s > 0) results.push({ score: s, type: "bluetooth", label: d.name, dev: d, connected: d.connected, paired: d.paired })
        }
        for (const n of wifiNetworks) {
            const s = root.fuzzyScore(searchQuery, n.ssid)
            if (s > 0) results.push({ score: s, type: "wifi", label: n.ssid, signal: n.signal, security: n.security, inUse: n.inUse })
        }
        for (const row of root.pageRowIndex) {
            const s = root.fuzzyScore(searchQuery, row.label)
            if (s > 0) results.push(Object.assign({ score: s, type: "page_row" }, row))
        }
        for (const r of GitRepos.repos) {
            const s = root.fuzzyScore(searchQuery, r.name)
            if (s > 0) results.push({ score: s, type: "git_repo", label: r.name, r: r })
        }
        for (const st of DockerStatus.stacks) {
            if (st.name !== "") {
                const s = root.fuzzyScore(searchQuery, st.name)
                if (s > 0) results.push({ score: s, type: "docker_stack", label: st.name, s: st })
            }
            for (const c of st.containers) {
                const s = Math.max(root.fuzzyScore(searchQuery, c.name), root.fuzzyScore(searchQuery, c.service), root.fuzzyScore(searchQuery, c.image))
                if (s > 0) results.push({ score: s, type: "docker_container", label: st.name ? st.name + " / " + (c.service || c.name) : c.name, c: c, stack: st.name })
            }
        }
        for (const c of ProtonVpn.countries) {
            const s = Math.max(root.fuzzyScore(searchQuery, c.name), searchQuery.toUpperCase() === c.code ? 100 : 0)
            if (s > 0) results.push({ score: s, type: "vpn_country", label: c.name, code: c.code, name: c.name })
        }
        // "nl#12" lists that country's servers (loaded by onSearchQueryChanged)
        const vpnQuery = searchQuery.toUpperCase()
        if (vpnQuery.indexOf("#") > 0 && ProtonVpn.serversCountry === root._vpnSearchCountry) {
            for (const sv of ProtonVpn.servers.filter(sv => sv.name.startsWith(vpnQuery)).slice(0, 50))
                results.push({ score: 60, type: "vpn_server", label: sv.name, s: sv })
        }
        for (const l of layoutOptions) {
            const s = Math.max(root.fuzzyScore(searchQuery, l.label), root.fuzzyScore(searchQuery, l.desc))
            if (s > 0) results.push({ score: s, type: "layout", label: l.label, id: l.id, desc: l.desc })
        }
        for (const c of clipboardItems) {
            const s = root.fuzzyScore(searchQuery, c.preview)
            if (s > 0) results.push({ score: s, type: "clipboard", label: c.preview, line: c.line })
        }
        for (const s of root.systemSettingItems) {
            if (s.type === "section") continue
            const s2 = Math.max(root.fuzzyScore(searchQuery, s.label), s.type === "scale" ? root.fuzzyScore(searchQuery, "scale " + s.monitor.name) : 0)
            if (s2 > 0) results.push({ score: s2, type: "system_item", id: s.id, label: s.label, sub: s.sub || "", page: "system", index: root.systemSettingItems.indexOf(s), nav: s.type === "nav" ? s.page : "" })
        }
        for (const b of root.barModules) {
            const s2 = Math.max(root.fuzzyScore(searchQuery, b.label), root.fuzzyScore(searchQuery, b.id))
            if (s2 > 0) results.push({ score: s2, type: "bar_module", label: b.label, id: b.id, page: "bar", index: root.barModules.indexOf(b) })
        }
        for (const em of root.emojiList) {
            const s2 = root.fuzzyScore(searchQuery, em.n)
            if (s2 > 0) results.push({ score: s2, type: "emoji", label: em.n, e: em.e })
        }
        results.sort((a, b) => b.score - a.score)
        if (results.length === 0 && !mathResult) results.push({ type: "web", label: searchQuery })
        if (mathResult) results.unshift({ type: "math", label: mathResult.result, expr: mathResult.expr })
        return results
    }

    property var mathResult: {
        const q = searchQuery.trim()
        if (!q || isPathMode) return null
        if (!/^[\d\s\+\-\*\/\%\.\(\)\^]+$/.test(q)) return null
        if (!/[\+\-\*\/\%\^]/.test(q)) return null
        try {
            const val = eval(q.replace(/\^/g, "**"))
            if (typeof val !== "number" || !isFinite(val)) return null
            const formatted = Number.isInteger(val) ? String(val) : parseFloat(val.toPrecision(10)).toString()
            return { expr: q, result: formatted }
        } catch(e) { return null }
    }

    readonly property var paletteOptions: [
        { type: "section", label: "Dark" },
        { id: "mocha",       label: "Catppuccin Mocha",      swatches: ["#89b4fa","#a6e3a1","#f38ba8","#f9e2af","#94e2d5","#cba6f7"] },
        { id: "macchiato",   label: "Catppuccin Macchiato",  swatches: ["#8aadf4","#a6da95","#ed8796","#eed49f","#8bd5ca","#c6a0f6"] },
        { id: "frappe",      label: "Catppuccin Frappé",     swatches: ["#8caaee","#a6d189","#e78284","#e5c890","#81c8be","#ca9ee6"] },
        { id: "tokyo-night", label: "Tokyo Night",           swatches: ["#7aa2f7","#9ece6a","#f7768e","#e0af68","#73daca","#bb9af7"] },
        { id: "gruvbox",     label: "Gruvbox",               swatches: ["#83a598","#b8bb26","#fb4934","#fabd2f","#8ec07c","#d3869b"] },
        { id: "nord",        label: "Nord",                  swatches: ["#81a1c1","#a3be8c","#bf616a","#ebcb8b","#88c0d0","#b48ead"] },
        { id: "dracula",     label: "Dracula",               swatches: ["#6272a4","#50fa7b","#ff5555","#f1fa8c","#8be9fd","#bd93f9"] },
        { id: "rosepine",    label: "Rosé Pine",             swatches: ["#9ccfd8","#31748f","#eb6f92","#f6c177","#ebbcba","#c4a7e7"] },
        { id: "onedark",     label: "One Dark",              swatches: ["#61afef","#98c379","#e06c75","#e5c07b","#56b6c2","#c678dd"] },
        { id: "everforest",  label: "Everforest",            swatches: ["#7fbbb3","#a7c080","#e67e80","#dbbc7f","#83c092","#d699b6"] },
        { id: "solarized",   label: "Solarized Dark",        swatches: ["#268bd2","#859900","#dc322f","#b58900","#2aa198","#6c71c4"] },
        { type: "section", label: "Light" },
        { id: "latte",       label: "Catppuccin Latte",      swatches: ["#1e66f5","#40a02b","#d20f39","#df8e1d","#179299","#8839ef"] },
        { id: "solarized-light", label: "Solarized Light",   swatches: ["#268bd2","#859900","#dc322f","#b58900","#2aa198","#6c71c4"] },
        { id: "gruvbox-light", label: "Gruvbox Light",       swatches: ["#458588","#689d6a","#cc241d","#d79921","#689d6a","#b16286"] },
        { id: "nord-light",  label: "Nord Light",            swatches: ["#5e81ac","#a3be8c","#bf616a","#ebcb8b","#88c0d0","#b48ead"] },
        { id: "rosepine-dawn", label: "Rosé Pine Dawn",      swatches: ["#286983","#d7827e","#b4637a","#ea9d34","#56949f","#907aa9"] },
        { id: "onelight",    label: "One Light",             swatches: ["#4078f2","#50a14f","#e45649","#c18401","#0184bc","#a626a4"] },
    ]

    readonly property var layoutOptions: [
        { id: "dwindle",   label: "Dwindle",   desc: "Binary spiral tiling" },
        { id: "master",    label: "Master",    desc: "One main window, a stack beside it" },
        { id: "scrolling", label: "Scrolling", desc: "Columns on an endless horizontal strip" },
        { id: "monocle",   label: "Monocle",   desc: "One window fills the screen" },
    ]

    readonly property var barModules: [
        { id: "showMenu",       label: "Menu button" },
        { id: "showWorkspaces", label: "Workspaces" },
        { id: "showClock",      label: "Clock" },
        { id: "showMusic",      label: "Now playing" },
        { id: "showCpu",        label: "CPU" },
        { id: "busyOnlyCpu",    label: "CPU only when busy", toggle: true },
        { id: "showMemory",     label: "Memory" },
        { id: "busyOnlyMemory", label: "Memory only when busy", toggle: true },
        { id: "showGpu",        label: "GPU" },
        { id: "busyOnlyGpu",    label: "GPU only when busy", toggle: true },
        { id: "showInhibit",    label: "Keep awake" },
        { id: "showGit",        label: "Git repositories" },
        { id: "showDocker",     label: "Docker" },
        { id: "showClaude",     label: "Claude usage" },
        { id: "showVpn",        label: "Proton VPN" },
        { id: "showTray",       label: "System tray" },
        { id: "showNetwork",    label: "Network" },
        { id: "showBluetooth",  label: "Bluetooth" },
        { id: "showAudio",      label: "Sound" },
        { id: "showBattery",    label: "Battery" },
    ]

    property var mainItems: [
        { id: "apps",          label: "Applications",  icon: "apps" },
        { id: "clipboard",     label: "Clipboard",     icon: "clipboard" },
        { id: "emoji",         label: "Emoji",         icon: "emoji" },
        { id: "notifications", label: "Notifications", icon: "bell" },
        { id: "connections",   label: "Connections",   icon: "wifi" },
        { id: "developer",     label: "Developer",     icon: "git" },
        { id: "system",        label: "Settings",      icon: "cog" },
        { id: "power",         label: "Power",         icon: "power" },
    ]

    // Pages below the main menu that search can jump straight to
    readonly property var searchOnlyPages: [
        { id: "wifi",      label: "Wi-Fi",                   icon: "wifi",      parent: "connections" },
        { id: "bluetooth", label: "Bluetooth",               icon: "bluetooth", parent: "connections" },
        { id: "vpn",       label: "VPN",                     icon: "vpn",       parent: "connections" },
        { id: "git",       label: "Git",                     icon: "git",       parent: "developer" },
        { id: "docker",    label: "Docker",                  icon: "docker",    parent: "developer" },
        { id: "claude",    label: "Claude usage",            icon: "claude",    parent: "developer" },
        { id: "git_repos", label: "Choose Git repositories", icon: "git",       parent: "git" },
    ]

    // "Developer › Git" style path of a page, for search results
    function pagePath(id) {
        const all = mainItems.concat(searchOnlyPages)
        const names = []
        for (let p = id; p; p = pageParents[p]) {
            const m = all.find(x => x.id === p)
            if (m) names.unshift(m.label)
        }
        return names.join(" › ")
    }

    // Rows of the Connections and Developer sub-pages that search can jump to
    readonly property var pageRowIndex: {
        const rows = []
        if (root.btAdapter) {
            rows.push({ label: "Bluetooth on/off", page: "bluetooth", row: "bt_power", icon: "bluetooth" })
            if (root.btEnabled) {
                rows.push({ label: "Search for Bluetooth devices", page: "bluetooth", row: "bt_scan", icon: "radar" })
                rows.push({ label: "Visible to nearby devices", page: "bluetooth", row: "bt_discoverable", icon: "eye" })
            }
        }
        if (ProtonVpn.installed && ProtonVpn.loaded) {
            if (!ProtonVpn.signedIn)
                rows.push({ label: "Sign in to Proton VPN", page: "vpn", row: "vpn_signin", icon: "vpn" })
            else {
                rows.push({ label: ProtonVpn.connected ? "Disconnect VPN" : "Connect VPN", page: "vpn", row: "vpn_toggle", icon: "vpn" })
                rows.push({ label: "Sign out of Proton VPN", page: "vpn", row: "vpn_signout", icon: "logout" })
            }
        }
        rows.push({ label: "Fetch Git remotes", page: "git", row: "git_fetch", icon: "refresh" })
        rows.push({ label: "Refresh Claude usage", page: "claude", row: "claude_refresh", icon: "refresh" })
        for (const l of ClaudeUsage.limits)
            rows.push({ label: "Claude " + l.label, page: "claude", row: "claude_limit", limitId: l.id, icon: "claude",
                        sub: Math.round(l.pct) + "% used" + (l.resets_at ? " · " + ClaudeUsage.resetsIn(l.resets_at) : "") })
        return rows
    }

    readonly property var powerItems: [
        { id: "lock",      label: "Lock",      icon: "lock",      cmd: ["quickshell", "ipc", "-c", "default", "call", "lock", "lock"] },
        { id: "suspend",   label: "Suspend",   icon: "sleep",     cmd: ["systemctl", "suspend"] },
        { id: "hibernate", label: "Hibernate", icon: "hibernate", cmd: ["systemctl", "hibernate"] },
        { id: "logout",    label: "Log out",   icon: "logout",    cmd: ["sh", "-c", "hyprctl dispatch 'hl.dsp.exit()'"] },
        { id: "reboot",    label: "Restart",   icon: "restart",   cmd: ["systemctl", "reboot"] },
        { id: "shutdown",  label: "Shut down", icon: "power",     cmd: ["systemctl", "poweroff"], destructive: true },
    ]


    // Git, Docker and Claude pages share one list; devSection says which it shows.
    // An expanded Docker stack also lists its actions and containers.
    property string devSection: "git"
    readonly property bool isDevPage: page === "git" || page === "docker" || page === "claude"
    property string dockerExpanded: ""
    readonly property var devItems: {
        const items = []
        if (root.devSection === "git") {
            items.push({ type: "git_choose", label: "Choose repositories", icon: "pencil" })
            items.push({ type: "git_fetch",  label: "Fetch remotes",       icon: "refresh" })
            for (const r of GitRepos.shown) items.push({ type: "repo", r: r })
        } else if (root.devSection === "docker") {
            if (!DockerStatus.available)
                return [{ type: "section", note: true, label: "Docker daemon not reachable" }]
            if (DockerStatus.stacks.length === 0)
                return [{ type: "section", note: true, label: "No containers" }]
            for (const st of DockerStatus.composeStacks) {
                items.push({ type: "stack", s: st })
                if (st.name !== root.dockerExpanded) continue
                const up = DockerStatus.running(st) > 0
                items.push({ type: "stack_action", s: st, action: up ? "stop" : "start" })
                if (up) items.push({ type: "stack_action", s: st, action: "restart" })
                for (const c of st.containers) items.push({ type: "container", c: c, indented: true })
            }
            if (DockerStatus.looseContainers.length > 0 && DockerStatus.composeStacks.length > 0)
                items.push({ type: "section", label: "Other containers" })
            for (const c of DockerStatus.looseContainers) items.push({ type: "container", c: c })
        } else {
            items.push({ type: "claude_refresh", label: "Refresh usage", icon: "refresh" })
            if (ClaudeUsage.source === "")
                items.push({ type: "section", note: true, label: "No usage data yet" })
            for (const l of ClaudeUsage.limits) items.push({ type: "claude_limit", l: l })
        }
        return items
    }
    // Every repo under ~/dev, for choosing which ones the Developer page and Git bar module show
    readonly property var gitRepoItems: GitRepos.repos.slice().sort((a, b) => a.name.localeCompare(b.name))

    function dockerStackColor(st) {
        const r = DockerStatus.running(st)
        return r === 0 ? Theme.subtext
             : r < st.containers.length || DockerStatus.unhealthy(st) > 0 ? Theme.yellow
             : Theme.green
    }
    function dockerContainerColor(c) {
        return c.health === "unhealthy" ? Theme.red
             : c.state !== "running" ? Theme.subtext
             : c.health === "starting" ? Theme.yellow : Theme.green
    }
    function activateDevItem(item) {
        if (!item) return
        if (item.type === "git_choose") keyNav.navigateTo("git_repos")
        else if (item.type === "git_fetch") GitRepos.fetch()
        else if (item.type === "repo") { GitRepos.openTerminal(item.r); root.closeRequested() }
        else if (item.type === "stack") root.dockerExpanded = root.dockerExpanded === item.s.name ? "" : item.s.name
        else if (item.type === "stack_action") DockerStatus.stackAction(item.s.name, item.action)
        else if (item.type === "container") DockerStatus.containerAction(item.c.id, item.c.state === "running" ? "stop" : "start")
        else if (item.type === "claude_refresh") ClaudeUsage.refresh(true)
    }

    // Poll Git / Docker / Claude state while their page (or the Developer page,
    // which summarises them) is open, even with the bar modules off
    Binding { target: GitRepos; property: "pageOpen"; value: root.open && ["developer", "git", "git_repos"].includes(root.page) }
    Binding { target: DockerStatus; property: "pageOpen"; value: root.open && ["developer", "docker"].includes(root.page) }
    Binding { target: ClaudeUsage; property: "pageOpen"; value: root.open && ["developer", "claude"].includes(root.page) }
    Binding { target: ProtonVpn; property: "pageOpen"; value: root.open && ["connections", "vpn", "vpn_country"].includes(root.page) }


    readonly property var emojiList: [
        // smileys
        { e: "😀", n: "grinning face" },
        { e: "😃", n: "grinning face with big eyes" },
        { e: "😄", n: "grinning face with smiling eyes" },
        { e: "😁", n: "beaming face" },
        { e: "😆", n: "grinning squinting face" },
        { e: "😅", n: "grinning face with sweat" },
        { e: "🤣", n: "rolling on floor laughing" },
        { e: "😂", n: "face with tears of joy" },
        { e: "🙂", n: "slightly smiling face" },
        { e: "😉", n: "winking face" },
        { e: "😊", n: "smiling face with smiling eyes" },
        { e: "😇", n: "smiling face with halo" },
        { e: "🥰", n: "smiling face with hearts" },
        { e: "😍", n: "heart eyes" },
        { e: "🤩", n: "star struck" },
        { e: "😘", n: "face blowing a kiss" },
        { e: "😋", n: "face savoring food" },
        { e: "😎", n: "cool face with sunglasses" },
        { e: "😏", n: "smirking face" },
        { e: "😒", n: "unamused face" },
        { e: "😔", n: "pensive face" },
        { e: "😟", n: "worried face" },
        { e: "🙁", n: "slightly frowning face" },
        { e: "😢", n: "crying face" },
        { e: "😭", n: "loudly crying face" },
        { e: "😤", n: "face with steam from nose" },
        { e: "😠", n: "angry face" },
        { e: "😡", n: "enraged face" },
        { e: "🤬", n: "face with symbols on mouth" },
        { e: "🤯", n: "exploding head" },
        { e: "😱", n: "face screaming in fear" },
        { e: "😨", n: "fearful face" },
        { e: "😰", n: "anxious face with sweat" },
        { e: "🤔", n: "thinking face" },
        { e: "😬", n: "grimacing face" },
        { e: "😶", n: "face without mouth" },
        { e: "🥱", n: "yawning face" },
        { e: "😴", n: "sleeping face" },
        { e: "😷", n: "face with medical mask" },
        { e: "🤒", n: "face with thermometer" },
        { e: "🤕", n: "face with head bandage" },
        { e: "🤢", n: "nauseated face" },
        { e: "🤧", n: "sneezing face" },
        { e: "😵", n: "dizzy face" },
        { e: "🤑", n: "money mouth face" },
        { e: "😈", n: "smiling face with horns" },
        { e: "💀", n: "skull" },
        { e: "👻", n: "ghost" },
        { e: "👽", n: "alien" },
        { e: "🤖", n: "robot" },
        { e: "💩", n: "pile of poo" },
        // gestures
        { e: "👋", n: "waving hand" },
        { e: "✋", n: "raised hand" },
        { e: "👌", n: "ok hand" },
        { e: "✌️", n: "victory hand" },
        { e: "🤞", n: "crossed fingers" },
        { e: "👍", n: "thumbs up" },
        { e: "👎", n: "thumbs down" },
        { e: "✊", n: "raised fist" },
        { e: "👊", n: "oncoming fist" },
        { e: "👏", n: "clapping hands" },
        { e: "🙌", n: "raising hands" },
        { e: "🙏", n: "folded hands" },
        { e: "💪", n: "flexed biceps" },
        { e: "🤝", n: "handshake" },
        { e: "🖐️", n: "hand with fingers splayed" },
        { e: "🤙", n: "call me hand" },
        { e: "👈", n: "pointing left" },
        { e: "👉", n: "pointing right" },
        { e: "👆", n: "pointing up" },
        { e: "👇", n: "pointing down" },
        // animals
        { e: "🐶", n: "dog face" },
        { e: "🐱", n: "cat face" },
        { e: "🐭", n: "mouse face" },
        { e: "🐹", n: "hamster" },
        { e: "🐰", n: "rabbit face" },
        { e: "🦊", n: "fox" },
        { e: "🐻", n: "bear" },
        { e: "🐼", n: "panda" },
        { e: "🐨", n: "koala" },
        { e: "🐯", n: "tiger face" },
        { e: "🦁", n: "lion" },
        { e: "🐮", n: "cow face" },
        { e: "🐷", n: "pig face" },
        { e: "🐸", n: "frog" },
        { e: "🙈", n: "see no evil monkey" },
        { e: "🙉", n: "hear no evil monkey" },
        { e: "🙊", n: "speak no evil monkey" },
        { e: "🐔", n: "chicken" },
        { e: "🦆", n: "duck" },
        { e: "🦅", n: "eagle" },
        { e: "🦉", n: "owl" },
        { e: "🦋", n: "butterfly" },
        { e: "🐝", n: "honeybee" },
        { e: "🐛", n: "caterpillar" },
        { e: "🐌", n: "snail" },
        { e: "🐞", n: "lady beetle" },
        { e: "🦈", n: "shark" },
        { e: "🐬", n: "dolphin" },
        { e: "🐋", n: "whale" },
        // nature
        { e: "🌸", n: "cherry blossom" },
        { e: "🌺", n: "hibiscus" },
        { e: "🌻", n: "sunflower" },
        { e: "🌹", n: "rose" },
        { e: "🌷", n: "tulip" },
        { e: "🍀", n: "four leaf clover" },
        { e: "🌿", n: "herb" },
        { e: "🍃", n: "leaf fluttering in wind" },
        { e: "🍂", n: "fallen leaf" },
        { e: "🍁", n: "maple leaf" },
        { e: "🌱", n: "seedling" },
        { e: "🌵", n: "cactus" },
        { e: "🌴", n: "palm tree" },
        { e: "🌳", n: "deciduous tree" },
        { e: "🌲", n: "evergreen tree" },
        { e: "🌊", n: "water wave" },
        { e: "🔥", n: "fire" },
        { e: "⭐", n: "star" },
        { e: "🌟", n: "glowing star" },
        { e: "✨", n: "sparkles" },
        { e: "💫", n: "dizzy" },
        { e: "⚡", n: "lightning" },
        { e: "🌈", n: "rainbow" },
        { e: "🌙", n: "crescent moon" },
        { e: "☀️", n: "sun" },
        { e: "⛄", n: "snowman" },
        { e: "❄️", n: "snowflake" },
        // food & drink
        { e: "🍎", n: "red apple" },
        { e: "🍊", n: "tangerine" },
        { e: "🍋", n: "lemon" },
        { e: "🍇", n: "grapes" },
        { e: "🍓", n: "strawberry" },
        { e: "🍒", n: "cherries" },
        { e: "🍌", n: "banana" },
        { e: "🍉", n: "watermelon" },
        { e: "🥝", n: "kiwi fruit" },
        { e: "🍅", n: "tomato" },
        { e: "🥑", n: "avocado" },
        { e: "🌽", n: "ear of corn" },
        { e: "🥦", n: "broccoli" },
        { e: "🥕", n: "carrot" },
        { e: "🥔", n: "potato" },
        { e: "🍕", n: "pizza" },
        { e: "🍔", n: "hamburger" },
        { e: "🌮", n: "taco" },
        { e: "🌯", n: "burrito" },
        { e: "🍜", n: "steaming bowl" },
        { e: "🍣", n: "sushi" },
        { e: "🍦", n: "soft ice cream" },
        { e: "🎂", n: "birthday cake" },
        { e: "🍰", n: "shortcake" },
        { e: "🧁", n: "cupcake" },
        { e: "🍫", n: "chocolate bar" },
        { e: "🍭", n: "lollipop" },
        { e: "☕", n: "hot beverage" },
        { e: "🍵", n: "teacup" },
        { e: "🍺", n: "beer mug" },
        { e: "🍻", n: "clinking beer mugs" },
        { e: "🥂", n: "clinking glasses" },
        { e: "🍷", n: "wine glass" },
        { e: "🥃", n: "tumbler glass" },
        // travel & places
        { e: "🚗", n: "automobile" },
        { e: "🚕", n: "taxi" },
        { e: "🚌", n: "bus" },
        { e: "✈️", n: "airplane" },
        { e: "🚀", n: "rocket" },
        { e: "🛸", n: "flying saucer" },
        { e: "🚢", n: "ship" },
        { e: "⛵", n: "sailboat" },
        { e: "🏠", n: "house" },
        { e: "🏢", n: "office building" },
        { e: "🏥", n: "hospital" },
        { e: "🏦", n: "bank" },
        { e: "🏨", n: "hotel" },
        { e: "🌆", n: "cityscape at dusk" },
        { e: "🌉", n: "bridge at night" },
        { e: "⛺", n: "tent" },
        { e: "🏔️", n: "snow capped mountain" },
        { e: "🏖️", n: "beach with umbrella" },
        { e: "🏝️", n: "desert island" },
        { e: "🗺️", n: "world map" },
        // activities & sports
        { e: "⚽", n: "soccer ball" },
        { e: "🏀", n: "basketball" },
        { e: "🏈", n: "american football" },
        { e: "⚾", n: "baseball" },
        { e: "🎾", n: "tennis" },
        { e: "🏐", n: "volleyball" },
        { e: "🎱", n: "billiards" },
        { e: "🎮", n: "video game" },
        { e: "🎲", n: "game die" },
        { e: "🎭", n: "performing arts" },
        { e: "🎨", n: "artist palette" },
        { e: "🎬", n: "clapper board" },
        { e: "🎤", n: "microphone" },
        { e: "🎧", n: "headphones" },
        { e: "🎼", n: "musical score" },
        { e: "🎹", n: "musical keyboard" },
        { e: "🥁", n: "drum" },
        { e: "🎸", n: "guitar" },
        { e: "🎺", n: "trumpet" },
        { e: "🎻", n: "violin" },
        { e: "🎪", n: "circus tent" },
        { e: "🏆", n: "trophy" },
        { e: "🥇", n: "first place medal" },
        { e: "🥈", n: "second place medal" },
        { e: "🥉", n: "third place medal" },
        { e: "🎯", n: "bullseye" },
        // objects
        { e: "💻", n: "laptop" },
        { e: "🖥️", n: "desktop computer" },
        { e: "📱", n: "mobile phone" },
        { e: "📷", n: "camera" },
        { e: "📺", n: "television" },
        { e: "📻", n: "radio" },
        { e: "🔋", n: "battery" },
        { e: "💡", n: "light bulb" },
        { e: "🔦", n: "flashlight" },
        { e: "📝", n: "memo" },
        { e: "📄", n: "page" },
        { e: "📊", n: "bar chart" },
        { e: "📌", n: "pushpin" },
        { e: "📍", n: "round pushpin" },
        { e: "✂️", n: "scissors" },
        { e: "🔒", n: "locked" },
        { e: "🔓", n: "unlocked" },
        { e: "🔑", n: "key" },
        { e: "🔨", n: "hammer" },
        { e: "🔧", n: "wrench" },
        { e: "⚙️", n: "gear" },
        { e: "🔬", n: "microscope" },
        { e: "🔭", n: "telescope" },
        { e: "📡", n: "satellite antenna" },
        { e: "💉", n: "syringe" },
        { e: "💊", n: "pill" },
        { e: "🚪", n: "door" },
        { e: "🎁", n: "wrapped gift" },
        { e: "🎀", n: "ribbon" },
        { e: "🎉", n: "party popper" },
        { e: "🎊", n: "confetti ball" },
        { e: "💰", n: "money bag" },
        { e: "💳", n: "credit card" },
        { e: "📦", n: "package" },
        { e: "🗑️", n: "wastebasket" },
        // symbols & hearts
        { e: "❤️", n: "red heart" },
        { e: "🧡", n: "orange heart" },
        { e: "💛", n: "yellow heart" },
        { e: "💚", n: "green heart" },
        { e: "💙", n: "blue heart" },
        { e: "💜", n: "purple heart" },
        { e: "🖤", n: "black heart" },
        { e: "🤍", n: "white heart" },
        { e: "💔", n: "broken heart" },
        { e: "❣️", n: "heart exclamation" },
        { e: "💕", n: "two hearts" },
        { e: "💖", n: "sparkling heart" },
        { e: "💘", n: "heart with arrow" },
        { e: "♻️", n: "recycling symbol" },
        { e: "✅", n: "check mark button" },
        { e: "❌", n: "cross mark" },
        { e: "⭕", n: "hollow red circle" },
        { e: "⚠️", n: "warning" },
        { e: "💯", n: "hundred points" },
        { e: "❓", n: "question mark" },
        { e: "❗", n: "exclamation mark" },
        { e: "‼️", n: "double exclamation mark" },
        { e: "🌐", n: "globe with meridians" },
        { e: "🚩", n: "triangular flag" },
    ]

    function copyEmoji(e) {
        clipProc.command = ["sh", "-c", "printf '%s' \"$1\" | wl-copy", "--", e]
        clipProc.running = false
        clipProc.running = true
        root.notifyClipboardCopy()
    }

    function _enterPage(pg) {
        page = pg
        selectedIndex = 0
        const stack = []
        for (let child = pg, p = pageParents[pg]; p; child = p, p = pageParents[p])
            stack.unshift({ page: p, index: Math.max(0, (hubChildren[p] || []).indexOf(child)) })
        if (stack.length > 0) navStack = stack
        Qt.callLater(() => keyNav.skipSections())
    }

    function navigate(pg) {
        _pendingPage = pg
        if (open) {
            var _isSearch = (pg === "search")
            immediateSearch = _isSearch
            navStack = []
            _enterPage(_isSearch ? "main" : pg)
            searchQuery = ""
            vimSearchMode = false
        }
    }

    onOpenChanged: {
        if (open) {
            monitorName = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
            var _isSearch = _pendingPage === "search"
            immediateSearch = _isSearch
            navStack = []
            _enterPage(_isSearch ? "main" : _pendingPage)
            searchQuery = ""
            vimSearchMode = false
            wifiPasswordMode = false
            wifiPasswordInput = ""
            wifiPendingNetwork = null
            wifiError = ""
            vpnResetPrompt()
            GitRepos.refresh()
            DockerStatus.refresh()
            ClaudeUsage.refresh(false)
            Qt.callLater(() => keyNav.forceActiveFocus())
        } else {
            _pendingPage = "main"
        }
    }

    // ── Discovery processes ────────────────────────────────────
    Process {
        id: listProc
        command: ["sh", "-c", "ls \"$HOME/wallpapers/\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.wallpaperFiles = this.text.trim().split("\n").filter(f => f.length > 0)
            }
        }
    }

    Process {
        id: appsProc
        command: ["sh", "-c", "python3 \"$HOME/.config/quickshell/scripts/list_apps.py\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0)
                    root.appsList = lines.map(line => {
                        const parts = line.split("\t")
                        return { name: parts[0] || "", exec: parts[1] || "", icon: parts[2] || "", terminal: parts[3] === "true" }
                    }).filter(a => a.name && a.exec)
            }
        }
    }

    Timer {
        id: appsAutoRefreshTimer
        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            if (!appsProc.running) {
                appsProc.running = true
            }
        }
    }

    Process {
        id: awwwProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    Process {
        id: extractPaletteProc
        stderr: StdioCollector {}
        stdout: StdioCollector {
            onStreamFinished: {
                root.extractingPalette = false
                const parts = this.text.trim().split(' ')
                if (parts.length !== 11) return
                Theme._target = { base: parts[0], surface: parts[1], border: parts[2], text: parts[3], subtext: parts[4], blue: parts[5], green: parts[6], red: parts[7], yellow: parts[8], teal: parts[9], purple: parts[10] }
                Theme.base    = parts[0]
                Theme.surface = parts[1]
                Theme.border  = parts[2]
                Theme.text    = parts[3]
                Theme.subtext = parts[4]
                Theme.blue    = parts[5]
                Theme.green   = parts[6]
                Theme.red     = parts[7]
                Theme.yellow  = parts[8]
                Theme.teal    = parts[9]
                Theme.purple  = parts[10]
                Theme.saveCustomPaletteColors(parts)
                Theme.updateKittyTheme()
                Theme.updateFirefoxTheme()
                Theme.updateSystemColorScheme()
                Theme.updateHyprlandBorder()
            }
        }
        onRunningChanged: { if (!running) root.extractingPalette = false }
    }

    function btSetScanning(on) {
        if (!root.btAdapter) return
        root.btAdapter.discovering = on
        root._btOwnsScan = on
    }

    on_BtPageActiveChanged: {
        if (_btPageActive && !btScanning) btSetScanning(true)
        else if (!_btPageActive && _btOwnsScan) btSetScanning(false)
    }

    function _connFirstRow() {
        const i = connItems.findIndex(it => it.type !== "section")
        return i >= 0 ? i : 0
    }

    onConnItemsChanged: {
        if (!isConnPage) return
        const key = _connSelectedKey
        const i = key ? connItems.findIndex(it => _connKey(it) === key) : -1
        selectedIndex = i >= 0 ? i : key ? Math.min(selectedIndex, connItems.length - 1) : _connFirstRow()
        while (selectedIndex < connItems.length - 1 && connItems[selectedIndex]?.type === "section") selectedIndex++
        _connSelectedKey = key
        Qt.callLater(() => connListView.positionViewAtIndex(selectedIndex, ListView.Contain))
    }

    onSelectedIndexChanged: if (isConnPage)
        _connSelectedKey = selectedIndex === _connFirstRow() ? "" : _connKey(connItems[selectedIndex])

    // Enter on a device: pair it if new, otherwise connect or disconnect.
    function btActivate(d) {
        if (!d) return
        root.btError = ""
        if (d.pairing) { d.cancelPair(); return }
        if (!d.paired) {
            root.btPairingDev = d
            d.pair()
            return
        }
        if (d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting) return
        if (d.connected) d.disconnect()
        else d.connect()
    }

    function btForget(d) {
        if (!d || !(d.paired || d.connected)) return
        if (root.btPairingDev === d) root.btPairingDev = null
        d.forget()
    }

    function btOpenDetail(d) {
        if (!d || !(d.paired || d.connected)) return
        root.btDetailDev = d
        keyNav.navigateTo("bt_device")
    }

    // True when Right / l should open the selected device's detail page.
    function isBtNav() {
        const item = root.isConnPage ? root.connItems[root.selectedIndex] : null
        return !!item && item.type === "bt_device" && (item.dev.paired || item.dev.connected)
    }

    function btActivateDetailItem(item) {
        const d = root.btDetailDev
        if (!item || !d) return
        if (item.type === "btd_connect") root.btActivate(d)
        else if (item.type === "btd_output") { if (root.btDetailSink) Pipewire.preferredDefaultAudioSink = root.btDetailSink }
        else if (item.type === "btd_profile") {
            btProfileProc.command = ["pactl", "set-card-profile", "bluez_card." + root._btDetailMac, item.profile.id]
            btProfileProc.running = true
        }
        else if (item.type === "btd_trusted") d.trusted = !d.trusted
        else if (item.type === "btd_blocked") d.blocked = !d.blocked
        else if (item.type === "btd_forget") { root.btForget(d); keyNav.goBack() }
    }

    // Bluetooth audio cards and their profiles, from pipewire-pulse.
    Process {
        id: btCardsProc
        function refresh() { running = false; running = true }
        command: ["pactl", "-f", "json", "list", "cards"]
        stdout: StdioCollector {
            onStreamFinished: {
                let cards
                try { cards = JSON.parse(this.text) } catch (e) { return }
                const out = {}
                for (const c of cards) {
                    if (!c.name.startsWith("bluez_card.")) continue
                    const profiles = []
                    for (const id in c.profiles) {
                        const p = c.profiles[id]
                        if (id === "off" || !p.available) continue
                        const codec = (p.description.match(/codec ([^)]+)/) || [])[1] || ""
                        const hifi = id.startsWith("a2dp")
                        profiles.push({ id, priority: p.priority, hifi,
                                        label: hifi ? "High fidelity" : "Headset",
                                        sub: (hifi ? "Music, no microphone" : "Calls, with microphone") + (codec ? " · " + codec : "") })
                    }
                    profiles.sort((a, b) => (b.hifi - a.hifi) || b.priority - a.priority)
                    out[c.name] = { active: c.active_profile, profiles }
                }
                root.btCards = out
            }
        }
    }

    Process {
        id: btProfileProc
        onRunningChanged: if (!running) btCardsProc.refresh()
    }

    // The audio card shows up a moment after the device connects.
    Connections {
        target: root.btDetailDev
        ignoreUnknownSignals: true
        function onConnectedChanged() { btCardsDelay.restart() }
    }

    Timer {
        id: btCardsDelay
        interval: 1500
        onTriggered: btCardsProc.refresh()
    }

    function vpnActivateItem(item) {
        if (!item) return
        if (item.type === "vpn_signin") {
            ProtonVpn.signinError = ""
            root.vpnInput = ""
            root.vpnFormStep = "username"
        }
        else if (item.type === "vpn_toggle") { if (ProtonVpn.connected) ProtonVpn.disconnect(); else ProtonVpn.connect("") }
        else if (item.type === "vpn_country") root.vpnOpenCountry(item)
        else if (item.type === "vpn_signout") ProtonVpn.signOut()
    }

    function vpnOpenCountry(item) {
        root.vpnDetailCountry = { code: item.code, name: item.name }
        ProtonVpn.loadServers(item.code)
        keyNav.navigateTo("vpn_country")
    }

    function vpnActivateServerItem(item) {
        const c = root.vpnDetailCountry
        if (!item || !c) return
        if (item.type === "vpns_fastest") ProtonVpn.connect(c.code)
        else if (item.type === "vpns_server" && item.s.online) {
            if (item.s.name === ProtonVpn.server && ProtonVpn.connected) ProtonVpn.disconnect()
            else ProtonVpn.connectServer(item.s.name)
        }
    }

    // Enter in the sign-in prompt
    function vpnSubmitPrompt() {
        const stage = root.vpnPromptStage
        const text = root.vpnInput
        if (stage === "username") {
            if (text.trim() === "") return
            root.vpnUsername = text.trim()
            root.vpnFormStep = "password"
        } else if (stage === "password") {
            if (text === "") return
            ProtonVpn.signIn(root.vpnUsername, text)
        } else if (stage === "code" || stage === "pin") {
            if (text === "") return
            ProtonVpn.submitSignin(text)
        } else if (stage === "insert") {
            ProtonVpn.submitSignin("")
        } else return
        root.vpnInput = ""
    }

    // Ctrl+V in the sign-in prompt, e.g. a password from a password manager
    Process {
        id: vpnPasteProc
        command: ["wl-paste", "--no-newline"]
        stdout: StdioCollector {
            onStreamFinished: root.vpnInput += this.text.replace(/[\r\n]/g, "")
        }
    }

    function vpnResetPrompt() {
        if (ProtonVpn.signingIn) ProtonVpn.cancelSignin()
        root.vpnFormStep = ""
        root.vpnInput = ""
    }

    Connections {
        target: ProtonVpn
        // A failed sign-in goes back to the password, with the error under it
        function onSigninFinished(ok) {
            root.vpnFormStep = ok ? "" : "password"
            root.vpnInput = ""
        }
    }

    function btActivateItem(item) {
        if (!item) return
        if (item.type === "bt_power") { if (root.btAdapter) root.btAdapter.enabled = !root.btEnabled }
        else if (item.type === "bt_scan") root.btSetScanning(!root.btScanning)
        else if (item.type === "bt_discoverable") { if (root.btAdapter) root.btAdapter.discoverable = !root.btAdapter.discoverable }
        else if (item.type === "bt_device") root.btActivate(item.dev)
    }

    Connections {
        target: root.btPairingDev
        ignoreUnknownSignals: true
        function onPairingChanged() { if (!root.btPairingDev.pairing) btPairCheck.restart() }
    }

    // `pairing` drops before `paired` is updated, so check a moment later.
    Timer {
        id: btPairCheck
        interval: 400
        onTriggered: {
            const d = root.btPairingDev
            root.btPairingDev = null
            if (!d) return
            if (d.paired) {
                d.trusted = true
                d.connect()
            } else {
                root.btError = "Couldn't pair with " + d.name
            }
        }
    }

    Process {
        id: wifiListProc
        command: ["python3", "-c",
            "import subprocess\n" +
            "def run(*c): return subprocess.run(list(c), capture_output=True, text=True).stdout\n" +
            "al = run('nmcli','-e','no','-t','-f','ACTIVE,SSID','dev','wifi').split('\\n')\n" +
            "active = next((':'.join(l.split(':')[1:]) for l in al if l.startswith('yes:')), '')\n" +
            "known = set(run('nmcli','-e','no','-t','-f','NAME','connection','show').strip().split('\\n'))\n" +
            "seen = set()\n" +
            "for l in run('nmcli','-e','no','-t','-f','SSID,SIGNAL,SECURITY','dev','wifi','list').strip().split('\\n'):\n" +
            " if not l: continue\n" +
            " p = l.split(':')\n" +
            " if len(p) < 3: continue\n" +
            " sec = p[-1]; sig = p[-2]; ssid = ':'.join(p[:-2])\n" +
            " if not ssid or not sig.isdigit() or ssid in seen: continue\n" +
            " seen.add(ssid)\n" +
            " iu = 'yes' if ssid == active else 'no'\n" +
            " kn = 'yes' if ssid in known else 'no'\n" +
            " print(iu + '\\t' + ssid + '\\t' + sig + '\\t' + sec + '\\t' + kn)\n"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const nets = []
                for (const line of this.text.trim().split("\n")) {
                    if (!line) continue
                    const p = line.split("\t")
                    if (p.length < 5) continue
                    const inUse = p[0] === "yes"
                    const ssid = p[1]
                    const signal = parseInt(p[2])
                    const security = p[3]
                    const known = p[4] === "yes"
                    if (!ssid || isNaN(signal)) continue
                    nets.push({ ssid, signal, security, inUse, known })
                }
                nets.sort((a, b) => (a.inUse !== b.inUse) ? (a.inUse ? -1 : 1) : b.signal - a.signal)
                root.wifiNetworks = nets
                root.wifiScanning = false
            }
        }
    }

    Process {
        id: wifiActionProc
        stdout: StdioCollector {}
        stderr: StdioCollector {
            onStreamFinished: {
                const msg = this.text.trim()
                if (msg) { root.wifiError = msg; wifiErrorTimer.restart() }
            }
        }
        onRunningChanged: {
            if (!running) { root.wifiScanning = true; wifiListProc.running = true }
        }
    }

    // Enter on a network: connect, disconnect, or ask for its password first.
    function activateWifi(net) {
        if (!net) return
        if (net.inUse || net.security === "" || net.known) {
            root.connectWifi(net)
        } else {
            root.wifiPendingNetwork = net
            root.wifiPasswordInput = ""
            root.wifiPasswordMode = true
        }
    }

    function rescanWifi() {
        root.wifiScanning = true
        wifiRescanProc.running = false
        wifiRescanProc.running = true
    }

    function connectWifi(network) {
        if (wifiActionProc.running) return
        if (network.inUse) {
            wifiActionProc.command = ["sh", "-c",
                "iface=$(nmcli -t -f DEVICE,TYPE dev | awk -F: '$2==\"wifi\"{print $1; exit}'); " +
                "nmcli dev disconnect \"$iface\" 2>/dev/null"
            ]
        } else {
            wifiActionProc.command = ["nmcli", "--wait", "15", "dev", "wifi", "connect", network.ssid]
        }
        root.wifiScanning = true
        wifiActionProc.running = true
    }

    function connectWifiPassword(network, password) {
        if (wifiActionProc.running) return
        wifiActionProc.command = password === ""
            ? ["nmcli", "--wait", "15", "dev", "wifi", "connect", network.ssid]
            : ["nmcli", "--wait", "15", "dev", "wifi", "connect", network.ssid, "password", password]
        root.wifiScanning = true
        wifiActionProc.running = true
    }

    function forgetWifi(network) {
        if (wifiActionProc.running) return
        wifiActionProc.command = ["nmcli", "connection", "delete", network.ssid]
        root.wifiScanning = true
        wifiActionProc.running = true
    }

    Process {
        id: wifiRescanProc
        command: ["nmcli", "dev", "wifi", "rescan"]
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onRunningChanged: {
            if (!running) { root.wifiScanning = true; wifiListProc.running = true }
        }
    }

    Timer {
        id: wifiErrorTimer
        interval: 3500
        onTriggered: root.wifiError = ""
    }

    Process {
        id: layoutQueryProc
        command: ["sh", "-c", "hyprctl -j getoption general:layout 2>/dev/null"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim())
                    if (obj.str) root.currentLayout = obj.str
                } catch(e) {}
            }
        }
    }

    Process { id: saveItemsProc }
    Process { id: saveTagsProc }
    Process { id: clipProc; stdout: StdioCollector {} }

    Process {
        id: loadTagsProc
        command: ["sh", "-c",
            "cat \"$HOME/wallpapers/.tags\" 2>/dev/null || echo '{}'"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.wallpaperTags = JSON.parse(this.text.trim()) } catch(e) {}
            }
        }
    }

    Process {
        id: loadWpConfigProc
        command: ["sh", "-c",
            "printf '%s' \"$(cat \"$HOME/wallpapers/.tag-hints\" 2>/dev/null)\"; echo '---'; " +
            "cat \"$HOME/wallpapers/.min-cat-size\" 2>/dev/null || echo '1'; echo '---'; " +
            "ls \"$HOME/wallpapers/\" 2>/dev/null | grep -icE '\\.(jpg|jpeg|png|webp|gif)$'; echo '---'; " +
            "python3 -c \"import sys,json; d=json.load(open(sys.argv[1])); print(len(d))\" \"$HOME/wallpapers/.tags\" 2>/dev/null || echo '0'; echo '---'; " +
            "cat \"$HOME/wallpapers/.vision-model\" 2>/dev/null || echo 'moondream'; echo '---'; " +
            "cat \"$HOME/wallpapers/.text-model\" 2>/dev/null || echo 'qwen2.5-coder:7b'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split("---")
                root.wpTagHints = (parts[0] || "").trim()
                const n = parseInt((parts[1] || "1").trim())
                root.wpMinCat = isNaN(n) ? 1 : Math.max(1, n)
                const total = parseInt((parts[2] || "0").trim())
                root.wpTotal = isNaN(total) ? 0 : total
                const tagged = parseInt((parts[3] || "0").trim())
                root.wpTagged = isNaN(tagged) ? 0 : tagged
                root.wpVisionModel = (parts[4] || "moondream").trim()
                root.wpTextModel   = (parts[5] || "qwen2.5-coder:7b").trim()
                ollamaCheckProc.running = false
                ollamaCheckProc.running = true
            }
        }
    }

    Process {
        id: saveWpHintsProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    Process {
        id: saveWpMinCatProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    Process {
        id: wpAutoTagProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onRunningChanged: {
            root.wpTagging = running
            if (!running) {
                loadWpConfigProc.running = false
                loadWpConfigProc.running = true
            }
        }
    }

    Process {
        id: wpGenThumbProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onRunningChanged: { root.wpGenThumb = running }
    }

    Process {
        id: ollamaCheckProc
        command: ["sh", "-c", "curl -sf http://localhost:11434/api/tags 2>/dev/null || echo 'ERR'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const txt = this.text.trim()
                if (txt === "ERR") {
                    root.wpOllamaOk = false
                    root.wpOllamaModels = []
                    return
                }
                try {
                    const data = JSON.parse(txt)
                    const names = data.models.map(m => m.name)
                    root.wpOllamaModels = names
                    root.wpOllamaOk = names.length > 0
                    const vi = names.indexOf(root.wpVisionModel)
                    root.wpVisionModelIdx = vi >= 0 ? vi : 0
                    if (vi < 0 && names.length) root.wpVisionModel = names[0]
                    const ti = names.indexOf(root.wpTextModel)
                    root.wpTextModelIdx = ti >= 0 ? ti : 0
                    if (ti < 0 && names.length) root.wpTextModel = names[0]
                } catch(e) {
                    root.wpOllamaOk = false
                    root.wpOllamaModels = []
                }
            }
        }
    }

    Process {
        id: saveVisionModelProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    Process {
        id: saveTextModelProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    signal clipboardCopyTriggered()

    function notifyClipboardCopy() {
        root.clipboardCopyTriggered()
    }

    Process {
        id: sysMonitorsProc
        running: true
        command: ["sh", "-c", "hyprctl -j monitors all 2>/dev/null; echo '---SEP---'; cat \"$HOME/.config/hypr/user-settings.lua\" 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parts = this.text.split('---SEP---')
                    const monitors = JSON.parse(parts[0])
                    const fileLines = (parts[1] || "").split('\n')
                    const fileLine = name => fileLines.find(l => (l.match(/hl\.monitor\(.*output\s*=\s*"([^"]+)"/) || [])[1] === name) || ""
                    root.systemMonitors = monitors.map(m => ({
                        name: m.name,
                        desc: m.model || m.name,
                        width: m.width, height: m.height,
                        refreshRate: m.refreshRate || 60,
                        x: m.x, y: m.y,
                        scale: m.scale || 1.0,
                        enabled: !m.disabled,
                        // Off without being disabled here: hypr/conf/lid.lua turned it
                        // off for a closed lid, so its saved rule is kept unchanged
                        lidOff: !!m.disabled && !/disabled\s*=\s*true/.test(fileLine(m.name)),
                        savedLine: fileLine(m.name)
                    }))
                    const names = new Set(monitors.map(m => m.name))
                    root._foreignMonitorLines = (parts[1] || "").split('\n').filter(l => {
                        const output = (l.match(/hl\.monitor\(.*output\s*=\s*"([^"]+)"/) || [])[1]
                        return output && !names.has(output)
                    })
                    root._sysMonitorsLoaded = true
                } catch(e) {}
            }
        }
    }

    readonly property var _sysOptionNames: [
        "input:sensitivity", "input:natural_scroll", "input:scroll_factor",
        "input:touchpad:natural_scroll", "input:touchpad:scroll_factor",
        "decoration:blur:enabled", "general:layout"
    ]

    Process {
        id: sysSensProc
        running: true
        // One getoption result per line, then the device list on the last line
        command: ["sh", "-c",
            "for o in " + root._sysOptionNames.join(" ") + "; do hyprctl -j getoption \"$o\" 2>/dev/null | tr -d '\\n'; echo; done; " +
            "hyprctl -j devices 2>/dev/null | tr -d '\\n'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split('\n')
                // getoption reports the value under its type: bool, float, int or str
                function opt(name) {
                    try {
                        const o = JSON.parse(lines[root._sysOptionNames.indexOf(name)])
                        for (const k of ["bool", "float", "int", "str"])
                            if (o[k] !== undefined) return o[k]
                    } catch(e) {}
                    return undefined
                }
                const asBool = v => v === true || v === 1
                const sens = opt("input:sensitivity")
                if (sens !== undefined) root.mouseSensitivity = Math.round(sens * 10) / 10
                const mNat = opt("input:natural_scroll")
                if (mNat !== undefined) root.mouseNaturalScroll = asBool(mNat)
                const mScroll = opt("input:scroll_factor")
                if (mScroll !== undefined) root.mouseScrollFactor = Math.round(mScroll * 10) / 10
                const tNat = opt("input:touchpad:natural_scroll")
                if (tNat !== undefined) root.naturalScroll = asBool(tNat)
                const tScroll = opt("input:touchpad:scroll_factor")
                if (tScroll !== undefined) root.scrollFactor = Math.round(tScroll * 20) / 20
                const blur = opt("decoration:blur:enabled")
                if (blur !== undefined) root.blurEnabled = asBool(blur)
                const layout = opt("general:layout")
                if (layout) root.currentLayout = layout
                try {
                    const dev = JSON.parse(lines[root._sysOptionNames.length])
                    root.hasTouchpad = (dev.mice || []).some(m => /touchpad|trackpad|synaptics|elan|glidepoint/i.test(m.name))
                } catch(e) {}
                root._sysOptionsLoaded = true
            }
        }
    }

    Process {
        id: sysApplyProc
        property bool refreshMonitors: false
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        // Hyprland may adjust a requested scale, so re-read what it settled on
        onExited: if (refreshMonitors) sysMonitorsRefresh.restart()
    }

    Timer {
        id: sysMonitorsRefresh
        interval: 600
        onTriggered: { sysMonitorsProc.running = false; sysMonitorsProc.running = true }
    }

    Process {
        id: wsRulesProc
        running: true
        command: ["sh", "-c",
            "hyprctl -j workspacerules 2>/dev/null; echo '---SEP---';" +
            "cat \"$HOME/.config/hypr/user-settings.lua\" 2>/dev/null; echo '---SEP---';" +
            "cat \"$HOME/.config/hypr/conf/monitors.lua\" 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parts = this.text.split('---SEP---')

                    // Try hyprctl first
                    let rules = []
                    try {
                        const raw = JSON.parse(parts[0].trim())
                        rules = raw
                            .map(r => ({ workspace: String(r.workspaceString || r.workspace || ""), monitor: r.monitor || "" }))
                            .filter(r => r.workspace && r.monitor && /^\d+$/.test(r.workspace))
                    } catch(e) {}

                    // Fall back to parsing config files (user-settings overrides hyprland.lua)
                    if (rules.length === 0) {
                        const fileRules = {}
                        for (const src of [parts[2] || "", parts[1] || ""]) {
                            for (const line of src.split('\n')) {
                                if (!line.includes('workspace_rule')) continue
                                const ws = (line.match(/workspace\s*=\s*"([^"]+)"/) || [])[1]
                                const mon = (line.match(/monitor\s*=\s*"([^"]+)"/) || [])[1]
                                if (ws && mon && /^\d+$/.test(ws)) fileRules[ws] = mon
                            }
                        }
                        rules = Object.entries(fileRules).map(([ws, mon]) => ({ workspace: ws, monitor: mon }))
                    }

                    root.workspaceRules = rules.sort((a, b) => parseInt(a.workspace) - parseInt(b.workspace))
                    root._sysRulesLoaded = true
                } catch(e) {}
            }
        }
    }

    function _shq(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    // user-settings.lua is fully generated from the live state below, so it
    // is only written once all of that state has been read back from Hyprland.
    function _writeUserSettings() {
        const b = v => v ? "true" : "false"
        const lines = ["-- Written by the Qaskade settings overlay (System page). Manual edits are overwritten."]
        for (const m of root.systemMonitors) {
            if (m.lidOff) {
                if (m.savedLine) lines.push(m.savedLine)
                continue
            }
            if (!m.enabled) {
                lines.push('hl.monitor({ output = "' + m.name + '", disabled = true })')
                continue
            }
            const mode = m.width > 0 ? m.width + "x" + m.height + "@" + (Math.round(m.refreshRate * 100) / 100) : "preferred"
            const pos = m.autoPos ? "auto" : m.x + "x" + m.y
            lines.push('hl.monitor({ output = "' + m.name + '", mode = "' + mode + '", position = "' + pos + '", scale = ' + m.scale + ' })')
        }
        for (const l of root._foreignMonitorLines) lines.push(l)
        for (const r of root.workspaceRules)
            lines.push('hl.workspace_rule({ workspace = "' + r.workspace + '", monitor = "' + r.monitor + '" })')
        lines.push('hl.config({ general = { layout = "' + root.currentLayout + '" } })')
        lines.push('hl.config({ input = { sensitivity = ' + root.mouseSensitivity +
                   ', natural_scroll = ' + b(root.mouseNaturalScroll) + ', scroll_factor = ' + root.mouseScrollFactor +
                   ', touchpad = { natural_scroll = ' + b(root.naturalScroll) + ', scroll_factor = ' + root.scrollFactor + ' } } })')
        lines.push('hl.config({ decoration = { blur = { enabled = ' + b(root.blurEnabled) + ' } } })')
        return "printf '%s\\n' " + lines.map(root._shq).join(" ") + " > \"$HOME/.config/hypr/user-settings.lua\""
    }

    // Applies `lua` live through `hyprctl eval` and persists everything.
    // Monitor rules only take effect on a reload, so those changes reload instead.
    function _applySystem(lua, reload) {
        const cmds = []
        if (lua) cmds.push("hyprctl eval " + root._shq(lua) + " >/dev/null")
        if (root._sysOptionsLoaded && root._sysMonitorsLoaded && root._sysRulesLoaded)
            cmds.push(root._writeUserSettings())
        if (reload) cmds.push("hyprctl reload >/dev/null")
        sysApplyProc.refreshMonitors = !!reload
        sysApplyProc.command = ["sh", "-c", cmds.join(" ; ")]
        sysApplyProc.running = false
        sysApplyProc.running = true
    }

    function setWorkspaceMonitor(ws, monitorName) {
        const arr = root.workspaceRules.filter(r => r.workspace !== ws)
        arr.push({ workspace: ws, monitor: monitorName })
        arr.sort((a, b) => parseInt(a.workspace) - parseInt(b.workspace))
        root.workspaceRules = arr
        root._applySystem('hl.workspace_rule({ workspace = "' + ws + '", monitor = "' + monitorName + '" })', false)
    }

    function _updateMonitor(name, changes) {
        root.systemMonitors = root.systemMonitors.map(m => m.name === name ? Object.assign({}, m, changes) : m)
        root._applySystem("", true)
    }

    function setMonitorScale(mon, scale) {
        if (Math.abs(mon.scale - scale) < 0.01) return
        root._updateMonitor(mon.name, { scale: scale })
    }

    function setMonitorEnabled(mon, enabled) {
        if (!enabled && root.systemMonitors.filter(m => m.enabled).length <= 1) return
        // A monitor coming back on is placed by Hyprland instead of at a stale position
        root._updateMonitor(mon.name, enabled ? { enabled: true, autoPos: true, lidOff: false } : { enabled: false, lidOff: false })
    }

    // Puts `mon` directly beside the other enabled monitors (top/left aligned),
    // then shifts the whole layout so it starts at 0x0.
    function placeMonitor(mon, side) {
        const others = root.systemMonitors.filter(m => m.enabled && m.name !== mon.name)
        if (!mon.enabled || others.length === 0) return
        const w = m => Math.round(m.width / m.scale)
        const h = m => Math.round(m.height / m.scale)
        const minX = Math.min(...others.map(m => m.x)), minY = Math.min(...others.map(m => m.y))
        const maxX = Math.max(...others.map(m => m.x + w(m))), maxY = Math.max(...others.map(m => m.y + h(m)))
        const pos = side === "left"  ? { x: minX - w(mon), y: minY }
                  : side === "right" ? { x: maxX,          y: minY }
                  : side === "up"    ? { x: minX,          y: minY - h(mon) }
                  :                    { x: minX,          y: maxY }
        const moved = root.systemMonitors.map(m => m.name === mon.name ? Object.assign({}, m, pos, { autoPos: false }) : m)
        const on = moved.filter(m => m.enabled)
        const ox = Math.min(...on.map(m => m.x)), oy = Math.min(...on.map(m => m.y))
        const placed = moved.map(m => m.enabled ? Object.assign({}, m, { x: m.x - ox, y: m.y - oy }) : m)
        if (placed.every((m, i) => m.x === root.systemMonitors[i].x && m.y === root.systemMonitors[i].y)) return
        root.systemMonitors = placed
        root._applySystem("", true)
    }

    // Slider-style settings: bounds, step and how the value is shown
    readonly property var sysRanges: ({
        sensitivity:   { min: -1,  max: 1,  step: 0.1,  decimals: 1, suffix: "" },
        mouse_scroll:  { min: 0.1, max: 3,  step: 0.1,  decimals: 1, suffix: "×" },
        scroll_factor: { min: 0.1, max: 3,  step: 0.05, decimals: 2, suffix: "×" },
        font_size:     { min: 8,   max: 20, step: 1,    decimals: 0, suffix: " px" },
    })

    function sysRangeValue(type) {
        return type === "sensitivity"   ? root.mouseSensitivity
             : type === "mouse_scroll"  ? root.mouseScrollFactor
             : type === "scroll_factor" ? root.scrollFactor
             : type === "font_size"     ? Theme.barFontSize
             : 0
    }

    function setSysRange(type, raw) {
        const r = root.sysRanges[type]
        if (!r) return
        const val = Math.round(Math.round(Math.max(r.min, Math.min(r.max, raw)) / r.step) * r.step * 100) / 100
        if (Math.abs(val - root.sysRangeValue(type)) < 0.001) return
        if (type === "sensitivity") {
            root.mouseSensitivity = val
            root._applySystem("hl.config({ input = { sensitivity = " + val + " } })", false)
        } else if (type === "mouse_scroll") {
            root.mouseScrollFactor = val
            root._applySystem("hl.config({ input = { scroll_factor = " + val + " } })", false)
        } else if (type === "scroll_factor") {
            root.scrollFactor = val
            root._applySystem("hl.config({ input = { touchpad = { scroll_factor = " + val + " } } })", false)
        } else if (type === "font_size") {
            Theme.barFontSize = val
        }
    }

    readonly property var monitorScales: [1, 1.25, 1.5, 2]

    function _stepScale(mon, dir, wrap) {
        const scales = root.monitorScales
        const ci = scales.findIndex(s => Math.abs(mon.scale - s) < 0.01)
        let ni = (ci < 0 ? 0 : ci) + dir
        ni = wrap ? (ni + scales.length) % scales.length : Math.max(0, Math.min(scales.length - 1, ni))
        root.setMonitorScale(mon, scales[ni])
    }

    // Left/Right on a system row. Returns false for rows without a value to
    // adjust, so the key keeps its usual back/forward meaning there.
    function isSystemNav() {
        return root.page === "system" && root.systemSettingItems[root.selectedIndex]?.type === "nav"
    }

    function adjustSystemItem(item, dir) {
        if (!item) return false
        if (root.sysRanges[item.type]) {
            root.setSysRange(item.type, root.sysRangeValue(item.type) + dir * root.sysRanges[item.type].step)
            return true
        }
        if (item.type === "scale" && item.monitor.enabled) {
            root._stepScale(item.monitor, dir, false)
            return true
        }
        return false
    }

    function systemToggleState(item) {
        return item.type === "mouse_natural"  ? root.mouseNaturalScroll
             : item.type === "natural_scroll" ? root.naturalScroll
             : item.type === "blur_toggle"    ? root.blurEnabled
             : item.type === "vim_binds"      ? Theme.vimBinds
             : item.type === "monitor_toggle" ? item.monitor.enabled
             : undefined
    }

    // Enter / click on a system row that isn't a nav row
    function toggleSystemItem(item) {
        if (!item) return
        const on = root.systemToggleState(item)
        if (item.type === "mouse_natural") {
            root.mouseNaturalScroll = !on
            root._applySystem("hl.config({ input = { natural_scroll = " + !on + " } })", false)
        } else if (item.type === "natural_scroll") {
            root.naturalScroll = !on
            root._applySystem("hl.config({ input = { touchpad = { natural_scroll = " + !on + " } } })", false)
        } else if (item.type === "blur_toggle") {
            root.blurEnabled = !on
            root._applySystem("hl.config({ decoration = { blur = { enabled = " + !on + " } } })", false)
        } else if (item.type === "vim_binds") {
            Theme.vimBinds = !on
        } else if (item.type === "monitor_toggle") {
            root.setMonitorEnabled(item.monitor, !on)
        } else if (item.type === "scale" && item.monitor.enabled) {
            root._stepScale(item.monitor, 1, true)
        }
    }

    property var clipboardItems: []

    Process {
        id: clipListProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0)
                root.clipboardItems = lines.map(l => {
                    const tab = l.indexOf("\t")
                    return tab === -1
                        ? { id: l, preview: l, line: l }
                        : { id: l.substring(0, tab), preview: l.substring(tab + 1), line: l }
                })
            }
        }
    }

    Process {
        id: clipDecodeProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    Process {
        id: clipDaemonProc
        command: ["sh", "-c", "pgrep -f 'wl-paste.*cliphist' || wl-paste --watch cliphist store &"]
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.page === "clipboard"
        onTriggered: if (!clipListProc.running) clipListProc.running = true
    }

    Timer {
        id: clearAllTimer
        onTriggered: Notifications.clearAll()
    }

    Process {
        id: powerProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    function runPowerAction(item) {
        root.closeRequested()
        powerProc.command = item.cmd
        powerProc.running = false
        // Small delay so the settings window closes before the action fires
        Qt.callLater(() => { powerProc.running = true })
    }

    function clearNotificationsAnimated() {
        const count = notifListView.count
        if (count === 0) return
        for (let i = 0; i < count; i++) {
            const item = notifListView.itemAtIndex(i)
            if (item) item.animateOut(i * 55)
        }
        clearAllTimer.interval = count * 55 + 260
        clearAllTimer.restart()
    }

    function copyClipboardItem(line) {
        clipDecodeProc.command = ["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "--", line]
        clipDecodeProc.running = false
        clipDecodeProc.running = true
        root.notifyClipboardCopy()
    }

    Process {
        id: homeDirProc
        command: ["sh", "-c", "printf '%s' \"$HOME\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.homeDir = this.text.trim()
        }
    }

    Process {
        id: lsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").filter(l => l.length > 0)
                root.fileEntries = lines.map(l => {
                    const isDir = l.endsWith("/")
                    const name = isDir ? l.slice(0, -1) : l
                    return { name: name, isDir: isDir, path: root.pathDir + name }
                })
            }
        }
    }

    Process {
        id: loadItemsProc
        command: ["sh", "-c", "cat $HOME/.config/quickshell/main-items 2>/dev/null"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const ids = this.text.trim().split(/\s+/).filter(id => id.length > 0)
                if (ids.length > 0) {
                    const order = {}
                    ids.forEach((id, i) => { order[id] = i })
                    const items = Array.from(root.mainItems)
                    items.sort((a, b) => (order[a.id] ?? 999) - (order[b.id] ?? 999))
                    root.mainItems = items
                }
            }
        }
    }

    function applyLayout(id) {
        root.currentLayout = id
        root._applySystem('hl.config({ general = { layout = "' + id + '" } })', false)
    }

    property string pendingWallpaper: ""
    property bool extractingPalette: false

    function extractWallpaperPalette() {
        if (root.wallpaperFiles.length === 0 || root.extractingPalette) return
        const file = root.wallpaperFiles[root.selectedIndex]
        const python = root.homeDir + "/.conda/envs/pywalfox/bin/python3"
        const script = root.homeDir + "/.config/quickshell/scripts/extract-palette.py"
        extractPaletteProc.command = [python, script, root.wallpapersDir + file]
        root.extractingPalette = true
        extractPaletteProc.running = false
        extractPaletteProc.running = true
    }

    function applyWallpaper(filename) {
        if (awwwProc.running) {
            pendingWallpaper = filename
        } else {
            pendingWallpaper = ""
            const types = ["fade", "left", "right", "top", "bottom", "wipe", "wave", "grow", "center", "any", "outer"]
            const type = types[Math.floor(Math.random() * types.length)]
            const cmd = ["awww", "img",
                "--transition-type", type,
                "--transition-duration", "0.5",
                "--transition-fps", "60"]
            if (root.monitorName) cmd.push("--outputs", root.monitorName)
            cmd.push(root.wallpapersDir + filename)
            awwwProc.command = cmd
            awwwProc.running = true
        }
    }

    function launchApp(exec, terminal) {
        const cmd = root.cleanExec(exec)
        if (terminal) {
            Quickshell.execDetached(["sh", "-c", "kitty -e " + cmd])
        } else {
            Quickshell.execDetached(["sh", "-c", cmd])
        }
    }

    function saveMainItems() {
        const ids = root.mainItems.map(m => m.id).join(" ")
        saveItemsProc.command = ["sh", "-c", "mkdir -p \"$HOME/.config/quickshell\" && printf '%s' '" + ids + "' > $HOME/.config/quickshell/main-items"]
        saveItemsProc.running = false
        saveItemsProc.running = true
    }

    function toggleBarModule(id) {
        if (typeof Theme[id] === "boolean") { Theme[id] = !Theme[id]; return }
        const positions = ["left", "center", "right", "disabled"]
        const current = Theme[id] || "disabled"
        const idx = positions.indexOf(current)
        Theme[id] = positions[(idx + 1) % positions.length]
    }

    function saveWallpaperTags() {
        const safe = JSON.stringify(root.wallpaperTags).replace(/'/g, "'\\''")
        saveTagsProc.command = ["sh", "-c",
            "printf '%s' '" + safe + "' > \"$HOME/wallpapers/.tags\""]
        saveTagsProc.running = false
        saveTagsProc.running = true
    }

    function toggleWallpaperTag(filename, tag) {
        tag = tag.trim().toLowerCase()
        if (!tag) return
        const tags = Array.from(root.wallpaperTags[filename] || [])
        const idx = tags.indexOf(tag)
        if (idx >= 0) tags.splice(idx, 1)
        else tags.push(tag)
        const updated = Object.assign({}, root.wallpaperTags)
        if (tags.length === 0) delete updated[filename]
        else updated[filename] = tags
        root.wallpaperTags = updated
        root.saveWallpaperTags()
    }

    function startWpAutoTag() {
        if (root.wpTagging || !root.homeDir || !root.wpOllamaOk) return
        wpAutoTagProc.command = ["python3",
            root.homeDir + "/.config/quickshell/scripts/auto-tag-wallpaper.py",
            "--min-cat", String(root.wpMinCat),
            "--vision-model", root.wpVisionModel,
            "--text-model", root.wpTextModel,
            "--retag"]
        wpAutoTagProc.running = false
        wpAutoTagProc.running = true
    }

    function setWpVisionModel(dir) {
        const n = root.wpOllamaModels.length
        if (!n) return
        const i = ((root.wpVisionModelIdx + dir) % n + n) % n
        root.wpVisionModelIdx = i
        root.wpVisionModel = root.wpOllamaModels[i]
        const safe = root.wpVisionModel.replace(/'/g, "'\\''")
        saveVisionModelProc.command = ["sh", "-c",
            "printf '%s' '" + safe + "' > \"$HOME/wallpapers/.vision-model\""]
        saveVisionModelProc.running = false
        saveVisionModelProc.running = true
    }

    function setWpTextModel(dir) {
        const n = root.wpOllamaModels.length
        if (!n) return
        const i = ((root.wpTextModelIdx + dir) % n + n) % n
        root.wpTextModelIdx = i
        root.wpTextModel = root.wpOllamaModels[i]
        const safe = root.wpTextModel.replace(/'/g, "'\\''")
        saveTextModelProc.command = ["sh", "-c",
            "printf '%s' '" + safe + "' > \"$HOME/wallpapers/.text-model\""]
        saveTextModelProc.running = false
        saveTextModelProc.running = true
    }

    function startWpGenThumbs() {
        if (root.wpGenThumb || !root.homeDir) return
        wpGenThumbProc.command = ["sh",
            root.homeDir + "/.config/quickshell/scripts/gen-thumbs.sh"]
        wpGenThumbProc.running = false
        wpGenThumbProc.running = true
    }

    function saveWpHints(hints) {
        root.wpTagHints = hints.trim()
        const safe = hints.replace(/'/g, "'\\''")
        saveWpHintsProc.command = ["sh", "-c",
            "printf '%s' '" + safe + "' > \"$HOME/wallpapers/.tag-hints\""]
        saveWpHintsProc.running = false
        saveWpHintsProc.running = true
    }

    function setWpMinCat(n) {
        n = Math.max(1, n)
        root.wpMinCat = n
        saveWpMinCatProc.command = ["sh", "-c",
            "printf '%d' " + n + " > \"$HOME/wallpapers/.min-cat-size\""]
        saveWpMinCatProc.running = false
        saveWpMinCatProc.running = true
    }


    Connections {
        target: awwwProc
        function onRunningChanged() {
            if (!awwwProc.running && root.pendingWallpaper !== "") {
                const next = root.pendingWallpaper
                root.pendingWallpaper = ""
                root.applyWallpaper(next)
            }
        }
    }

    Item {
        id: keyNav
        anchors.fill: parent
        clip: true
        focus: true


        property real offset: root.page !== "main" ? 1.0 : 0.0
        Behavior on offset {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Height the current page wants: its list's content below the list's
        // top, plus the bottom margin and any hint line under it.
        function listHeight(list, footer) {
            return list.y + list.contentHeight + 8 + (footer && footer.visible ? footer.height : 0)
        }
        readonly property real pageHeight: {
            if (searchActive) return listHeight(searchList)
            switch (root.page) {
            case "main":          return listHeight(mainList)
            case "apps":          return listHeight(appListView)
            case "connections":
            case "developer":     return listHeight(hubList)
            case "wifi":
            case "bluetooth":     return root.wifiPasswordMode ? 320 : listHeight(connListView, connHint)
            case "vpn":           return root.vpnPromptMode ? 320 : listHeight(connListView, connHint)
            case "clipboard":     return listHeight(clipListView)
            case "notifications": return listHeight(notifListView)
            case "system":        return listHeight(sysListView)
            case "power":         return listHeight(powerListView)
            case "git":
            case "docker":
            case "claude":        return listHeight(devListView, devHint)
            case "emoji":         return listHeight(emojiListView)
            case "bt_device":     return listHeight(btDetailList)
            case "vpn_country":   return listHeight(vpnServerList, vpnServerHint)
            case "layout":        return listHeight(layoutList)
            case "palette":       return listHeight(paletteList)
            case "bar":           return listHeight(barListView)
            case "git_repos":     return listHeight(gitRepoList)
            case "wallpapers":    return wpTagsColumn.y + wpTagsColumn.implicitHeight + 8
            default:              return root.maxHeight
            }
        }

        readonly property var level2Pages: ["palette", "bar", "layout", "monitor_layout", "wallpapers",
                                            "wifi", "bluetooth", "vpn", "git", "docker", "claude"]
        readonly property var level3Pages: ["bt_device", "vpn_country", "git_repos"]
        property real subOffset: level2Pages.indexOf(root.page) >= 0 || level3Pages.indexOf(root.page) >= 0 ? 1.0 : 0.0
        Behavior on subOffset {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        property real sub2Offset: level3Pages.indexOf(root.page) >= 0 ? 1.0 : 0.0
        Behavior on sub2Offset {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        readonly property bool searchActive: root.searchQuery !== "" || root.immediateSearch || (Theme.vimBinds && root.vimSearchMode)
        property real searchOpacity: searchActive ? 1.0 : 0.0
        Behavior on searchOpacity {
            NumberAnimation { duration: 140; easing.type: Easing.InOutQuad }
        }

        Keys.onPressed: event => {
            const inSearch = root.immediateSearch || (Theme.vimBinds ? root.vimSearchMode : root.searchQuery !== "")

            // WiFi password mode — intercept all input
            if (root.wifiPasswordMode) {
                if (event.key === Qt.Key_Escape) {
                    root.wifiPasswordMode = false
                    root.wifiPasswordInput = ""
                    root.wifiPendingNetwork = null
                } else if (event.key === Qt.Key_Backspace) {
                    root.wifiPasswordInput = root.wifiPasswordInput.slice(0, -1)
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.connectWifiPassword(root.wifiPendingNetwork, root.wifiPasswordInput)
                    root.wifiPasswordMode = false
                    root.wifiPasswordInput = ""
                    root.wifiPendingNetwork = null
                } else if (event.text.length > 0) {
                    root.wifiPasswordInput += event.text
                }
                event.accepted = true
                return
            }

            // VPN sign-in prompt — intercept all input
            if (root.vpnPromptMode) {
                if (event.key === Qt.Key_Escape) {
                    root.vpnResetPrompt()
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.vpnSubmitPrompt()
                } else if (event.key === Qt.Key_Tab) {
                    if (root.vpnPromptStage === "touch") ProtonVpn.useTotp()
                } else if (root.vpnPromptTakesText) {
                    if (event.key === Qt.Key_Backspace)
                        root.vpnInput = root.vpnInput.slice(0, -1)
                    else if (event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier))
                        vpnPasteProc.running = true
                    else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32)
                        root.vpnInput += event.text
                }
                event.accepted = true
                return
            }

            // Wallpaper tag-hints edit mode
            if (root.wpHintsEditMode) {
                if (event.key === Qt.Key_Escape) {
                    root.wpHintsEditMode = false
                    root.wpHintsInput = ""
                } else if (event.key === Qt.Key_Backspace) {
                    root.wpHintsInput = root.wpHintsInput.slice(0, -1)
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.saveWpHints(root.wpHintsInput)
                    root.wpHintsEditMode = false
                } else if (event.text.length > 0) {
                    root.wpHintsInput += event.text
                }
                event.accepted = true
                return
            }

            if (Theme.vimBinds && !inSearch && event.key === Qt.Key_I) {
                root.vimSearchMode = true
                event.accepted = true
                return
            }

            // With vim keys on, h/j/k/l act exactly like the arrow keys
            const vim = Theme.vimBinds && !inSearch
            const key = !vim ? event.key
                      : event.key === Qt.Key_H ? Qt.Key_Left
                      : event.key === Qt.Key_J ? Qt.Key_Down
                      : event.key === Qt.Key_K ? Qt.Key_Up
                      : event.key === Qt.Key_L ? Qt.Key_Right
                      : event.key

            if (event.key === Qt.Key_Escape) {
                if (inSearch) {
                    root.searchQuery = ""
                    root.immediateSearch = false
                    if (Theme.vimBinds) root.vimSearchMode = false
                } else if (root.page === "main") {
                    root.closeRequested()
                } else {
                    goBack()
                }
                event.accepted = true
                return
            }

            if (event.key === Qt.Key_Backspace && inSearch) {
                root.searchQuery = root.searchQuery.slice(0, -1)
                event.accepted = true
                return
            }

            if (key === Qt.Key_Up) {
                if (root.page === "monitor_layout") {
                    const mon = root.systemMonitors[root.selectedMonitorIdx]
                    if (mon) root.placeMonitor(mon, "up")
                    event.accepted = true
                    return
                }
                const shiftHeld = (event.modifiers & Qt.ShiftModifier) !== 0
                if (inSearch) {
                    if (root.selectedSearchIndex > 0) {
                        root.selectedSearchIndex--
                        searchList.positionViewAtIndex(Math.max(root.selectedSearchIndex - 1, 0), ListView.Contain)
                    }
                } else if (shiftHeld && root.page === "main" && root.selectedIndex > 0) {
                    const items = Array.from(root.mainItems)
                    const i = root.selectedIndex
                    const tmp = items[i]; items[i] = items[i - 1]; items[i - 1] = tmp
                    root.mainItems = items
                    root.selectedIndex = i - 1
                    root.saveMainItems()
                    mainList.positionViewAtIndex(Math.max(root.selectedIndex - 1, 0), ListView.Contain)
                } else if (root.selectedIndex > 0) {
                    const sectionItems = keyNav.sectionedItems()
                    let target = root.selectedIndex - 1
                    while (target > 0 && sectionItems && sectionItems[target]?.type === "section")
                        target--
                    if (!sectionItems || sectionItems[target]?.type !== "section")
                        root.selectedIndex = target
                    const upScroll = Math.max(root.selectedIndex - 1, 0)
                    if (root.page === "main")
                        mainList.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "palette")
                        paletteList.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "apps")
                        appListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.isConnPage)
                        connListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "bt_device")
                        btDetailList.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "vpn_country")
                        vpnServerList.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "layout")
                        layoutList.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "bar")
                        barListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "git_repos")
                        gitRepoList.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.isDevPage)
                        devListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "clipboard")
                        clipListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "notifications")
                        notifListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "system")
                        sysListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "power")
                        powerListView.positionViewAtIndex(upScroll, ListView.Contain)
                    else if (root.page === "emoji")
                        emojiListView.positionViewAtIndex(upScroll, ListView.Contain)
                }
                event.accepted = true
                return
            }

            if (key === Qt.Key_Down) {
                if (root.page === "monitor_layout") {
                    const mon = root.systemMonitors[root.selectedMonitorIdx]
                    if (mon) root.placeMonitor(mon, "down")
                    event.accepted = true
                    return
                }
                const shiftHeld = (event.modifiers & Qt.ShiftModifier) !== 0
                const maxIdx = root.page === "main"          ? root.mainItems.length - 1
                             : root.page === "palette"        ? root.paletteOptions.length - 1
                             : root.page === "apps"           ? Math.max(0, root.appsList.length - 1)
                             : root.isHubPage      ? root.hubItems.length - 1
                             : root.isConnPage    ? root.connItems.length - 1
                             : root.page === "bt_device"      ? root.btDetailItems.length - 1
                             : root.page === "vpn_country"    ? root.vpnServerItems.length - 1
                             : root.page === "layout"         ? root.layoutOptions.length - 1
                             : root.page === "bar"            ? Math.max(0, root.barModules.length - 1)
                             : root.page === "git_repos"      ? Math.max(0, root.gitRepoItems.length - 1)
                             : root.isDevPage      ? root.devItems.length - 1
                             : root.page === "clipboard"      ? Math.max(0, root.clipboardItems.length - 1)
                             : root.page === "notifications"  ? Math.max(0, notifListView.count - 1)
                             : root.page === "system"         ? Math.max(0, root.systemSettingItems.length - 1)
                             : root.page === "wallpapers"     ? 5
                             : root.page === "power"          ? root.powerItems.length - 1
                             : root.page === "emoji"          ? Math.max(0, root.emojiList.length - 1)
                             : 0
                if (inSearch) {
                    if (root.selectedSearchIndex < root.searchResults.length - 1) {
                        root.selectedSearchIndex++
                        searchList.positionViewAtIndex(root.selectedSearchIndex + 1, ListView.Contain)
                    }
                } else if (shiftHeld && root.page === "main" && root.selectedIndex < maxIdx) {
                    const items = Array.from(root.mainItems)
                    const i = root.selectedIndex
                    const tmp = items[i]; items[i] = items[i + 1]; items[i + 1] = tmp
                    root.mainItems = items
                    root.selectedIndex = i + 1
                    root.saveMainItems()
                    mainList.positionViewAtIndex(root.selectedIndex + 1, ListView.Contain)
                } else if (root.selectedIndex < maxIdx) {
                    root.selectedIndex++
                    const sectionItems = keyNav.sectionedItems()
                    while (sectionItems && sectionItems[root.selectedIndex]?.type === "section") {
                        if (root.selectedIndex < maxIdx) root.selectedIndex++
                        else break
                    }
                    const downScroll = root.selectedIndex + 1
                    if (root.page === "main")
                        mainList.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "palette")
                        paletteList.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "apps")
                        appListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.isConnPage)
                        connListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "bt_device")
                        btDetailList.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "vpn_country")
                        vpnServerList.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "layout")
                        layoutList.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "bar")
                        barListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "git_repos")
                        gitRepoList.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.isDevPage)
                        devListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "clipboard")
                        clipListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "notifications")
                        notifListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "system")
                        sysListView.positionViewAtIndex(Math.min(downScroll, root.systemSettingItems.length - 1), ListView.Contain)
                    else if (root.page === "power")
                        powerListView.positionViewAtIndex(downScroll, ListView.Contain)
                    else if (root.page === "emoji")
                        emojiListView.positionViewAtIndex(downScroll, ListView.Contain)
                }
                event.accepted = true
                return
            }

            if (key === Qt.Key_Left || key === Qt.Key_Right) {
                if (!inSearch) {
                    if (root.page === "monitor_layout") {
                        const mon = root.systemMonitors[root.selectedMonitorIdx]
                        if (mon) root.placeMonitor(mon, key === Qt.Key_Left ? "left" : "right")
                        event.accepted = true
                        return
                    } else if (root.page === "wallpapers") {
                        const dir = key === Qt.Key_Right ? 1 : -1
                        if (root.selectedIndex === 0) root.setWpMinCat(root.wpMinCat + dir)
                        else if (root.selectedIndex === 2) root.setWpVisionModel(dir)
                        else if (root.selectedIndex === 3) root.setWpTextModel(dir)
                        event.accepted = true
                        return
                    } else if (root.page === "system"
                               && root.adjustSystemItem(root.systemSettingItems[root.selectedIndex], key === Qt.Key_Right ? 1 : -1)) {
                        event.accepted = true
                        return
                    }
                    if (key === Qt.Key_Left && root.page !== "main") {
                        goBack()
                        event.accepted = true
                        return
                    }
                    if (key === Qt.Key_Right && root.page === "vpn" && root.connItems[root.selectedIndex]?.type === "vpn_country") {
                        root.vpnOpenCountry(root.connItems[root.selectedIndex])
                        event.accepted = true
                        return
                    }
                    if (key === Qt.Key_Right && root.isBtNav()) {
                        root.btOpenDetail(root.connItems[root.selectedIndex].dev)
                        event.accepted = true
                        return
                    }
                    if (key === Qt.Key_Right && root.isDevPage) {
                        const item = root.devItems[root.selectedIndex]
                        if (item && (item.type === "git_choose" || (item.type === "stack" && root.dockerExpanded !== item.s.name)))
                            root.activateDevItem(item)
                        event.accepted = true
                        return
                    }
                    if (key === Qt.Key_Right && (root.page === "main" || root.isHubPage || root.isSystemNav())) {
                        activateItem()
                        event.accepted = true
                        return
                    }
                }
            }

            if (event.key === Qt.Key_Tab) {
                if (root.page === "monitor_layout" && !inSearch) {
                    root.selectedMonitorIdx = (root.selectedMonitorIdx + 1) % root.systemMonitors.length
                    event.accepted = true
                    return
                }
            }

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (inSearch) activateSearchItem()
                else activateItem()
                event.accepted = true
                return
            }

            if (root.page === "monitor_layout" && !inSearch && event.text && event.text.length === 1) {
                const n = parseInt(event.text)
                if (!isNaN(n)) {
                    const ws = String(n === 0 ? 10 : n)
                    const mon = root.systemMonitors[root.selectedMonitorIdx]
                    if (mon) root.setWorkspaceMonitor(ws, mon.name)
                    event.accepted = true
                    return
                }
            }

            // R and Del act on the section the selection is in
            if (root.isConnPage && !inSearch) {
                const item = root.connItems[root.selectedIndex]
                if (event.key === Qt.Key_R) {
                    if (root.page === "wifi") root.rescanWifi()
                    else if (root.page === "vpn") ProtonVpn.refresh(true)
                    else root.btSetScanning(!root.btScanning)
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_Delete) {
                    if (item && item.type === "wifi" && item.net.known) root.forgetWifi(item.net)
                    else if (item && item.type === "bt_device") root.btForget(item.dev)
                    event.accepted = true
                    return
                }
            }

            if (root.page === "vpn_country" && !inSearch && event.key === Qt.Key_R) {
                if (root.vpnDetailCountry) ProtonVpn.loadServers(root.vpnDetailCountry.code)
                event.accepted = true
                return
            }

            if (root.page === "notifications" && !inSearch && event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
                const ni = notifListView.itemAtIndex(root.selectedIndex)
                if (ni) ni.copy()
                event.accepted = true
                return
            }

            if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32) {
                if (!Theme.vimBinds || inSearch) {
                    if (Theme.vimBinds && root.immediateSearch) root.vimSearchMode = true
                    root.searchQuery += event.text
                    root.immediateSearch = false
                    event.accepted = true
                }
            }
        }

        function navigateTo(pageId) {
            root.navStack = root.navStack.concat([{ page: root.page, index: root.selectedIndex }])
            root.page = pageId
            root.selectedIndex = 0
            if (pageId === "apps") {
                appsProc.running = false
                appsProc.running = true
            }
            Qt.callLater(skipSections)
        }

        // Item list of the current page when it has section rows, else null
        function sectionedItems() {
            return root.page === "palette"     ? root.paletteOptions
                 : root.page === "system"      ? root.systemSettingItems
                 : root.isConnPage ? root.connItems
                 : root.page === "bt_device"   ? root.btDetailItems
                 : root.page === "vpn_country" ? root.vpnServerItems
                 : root.isDevPage   ? root.devItems
                 : null
        }

        // Moves the selection off a section row onto the next real row
        function skipSections() {
            const items = sectionedItems()
            if (!items) return
            while (root.selectedIndex < items.length - 1 && items[root.selectedIndex]?.type === "section")
                root.selectedIndex++
        }

        function goBack() {
            if (root.navStack.length === 0) {
                root.page = "main"
                root.selectedIndex = 0
                return
            }
            const stack = Array.from(root.navStack)
            const prev = stack.pop()
            root.navStack = stack
            root.page = prev.page
            root.selectedIndex = prev.index
        }

        function activateItem() {
            if (root.page === "main") {
                const item = root.mainItems[root.selectedIndex]
                if (item) navigateTo(item.id)
            } else if (root.isHubPage) {
                const item = root.hubItems[root.selectedIndex]
                if (item) navigateTo(item.page)
            } else if (root.page === "palette") {
                const palette = root.paletteOptions[root.selectedIndex]
                if (palette && palette.type !== "section") Theme.name = palette.id
            } else if (root.page === "apps") {
                const app = root.appsList[root.selectedIndex]
                if (app) { root.launchApp(app.exec, app.terminal); root.closeRequested() }
            } else if (root.isConnPage) {
                const item = root.connItems[root.selectedIndex]
                if (item && item.type === "wifi") root.activateWifi(item.net)
                else if (root.page === "vpn") root.vpnActivateItem(item)
                else root.btActivateItem(item)
            } else if (root.page === "vpn_country") {
                root.vpnActivateServerItem(root.vpnServerItems[root.selectedIndex])
            } else if (root.page === "bt_device") {
                root.btActivateDetailItem(root.btDetailItems[root.selectedIndex])
            } else if (root.page === "wallpapers") {
                if (root.selectedIndex === 1) {
                    root.wpHintsInput = root.wpTagHints
                    root.wpHintsEditMode = true
                } else if (root.selectedIndex === 4 && !root.wpTagging) {
                    root.startWpAutoTag()
                } else if (root.selectedIndex === 5 && !root.wpGenThumb) {
                    root.startWpGenThumbs()
                }
            } else if (root.page === "layout") {
                const l = root.layoutOptions[root.selectedIndex]
                if (l) root.applyLayout(l.id)
            } else if (root.page === "bar") {
                const mod = root.barModules[root.selectedIndex]
                if (mod) root.toggleBarModule(mod.id)
            } else if (root.page === "git_repos") {
                const r = root.gitRepoItems[root.selectedIndex]
                if (r) GitRepos.setHidden(r.name, GitRepos.hidden.indexOf(r.name) < 0)
            } else if (root.isDevPage) {
                root.activateDevItem(root.devItems[root.selectedIndex])
            } else if (root.page === "clipboard") {
                const item = root.clipboardItems[root.selectedIndex]
                if (item) { root.copyClipboardItem(item.line); root.closeRequested() }
            } else if (root.page === "notifications") {
                const ni = notifListView.itemAtIndex(root.selectedIndex)
                if (ni) ni.dismiss()
            } else if (root.page === "power") {
                const item = root.powerItems[root.selectedIndex]
                if (item) root.runPowerAction(item)
            } else if (root.page === "emoji") {
                const emoji = root.emojiList[root.selectedIndex]
                if (emoji) { root.copyEmoji(emoji.e); root.closeRequested() }
            } else if (root.page === "system") {
                const item = root.systemSettingItems[root.selectedIndex]
                if (!item || item.type === "section") return
                if (item.type === "nav") navigateTo(item.page)
                else root.toggleSystemItem(item)
            }
        }

        function activateSearchItem() {
            const result = root.searchResults[root.selectedSearchIndex]
            if (!result) return
            if (result.type === "web") {
                Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(root.searchQuery)])
                root.closeRequested()
                return
            }
            if (result.type === "math") {
                clipProc.command = ["sh", "-c", "printf '%s' '" + result.label + "' | wl-copy"]
                clipProc.running = false
                clipProc.running = true
                root.notifyClipboardCopy()
                root.searchQuery = ""
                return
            }
            if (result.type === "file") {
                if (result.isDir) {
                    root.searchQuery = result.path + "/"
                } else {
                    Quickshell.execDetached(["xdg-open", result.path])
                    root.closeRequested()
                }
                return
            }
            if (result.type === "wallpaper") root.applyWallpaper(result.file)
            else if (result.type === "palette") Theme.name = result.id
            else if (result.type === "app") { root.launchApp(result.exec, result.terminal); root.closeRequested() }
            else if (result.type === "bluetooth") { root.btActivate(result.dev); return }
            else if (result.type === "wifi") {
                if (result.inUse || result.security === "" || result.known) {
                    root.connectWifi(result)
                } else {
                    root.wifiPendingNetwork = result
                    root.wifiPasswordInput = ""
                    root.wifiPasswordMode = true
                    root.searchQuery = ""
                    root._enterPage("wifi")
                }
                return
            }
            else if (result.type === "layout") { root.applyLayout(result.id) }
            else if (result.type === "vpn_country") {
                // Already there: show its servers instead
                if (root.vpnCountry === result.code) {
                    root.searchQuery = ""
                    root._enterPage("vpn")
                    root.vpnOpenCountry(result)
                    return
                }
                ProtonVpn.connect(result.code)
            }
            else if (result.type === "vpn_server") {
                if (!result.s.online) return
                if (ProtonVpn.connected && ProtonVpn.server === result.s.name) ProtonVpn.disconnect()
                else ProtonVpn.connectServer(result.s.name)
            }
            else if (result.type === "menu") root._enterPage(result.id)
            else if (result.type === "page_row") {
                root._enterPage(result.page)
                Qt.callLater(() => {
                    const items = result.page === "bluetooth" || result.page === "vpn" ? root.connItems : root.devItems
                    const i = items.findIndex(it => it.type === result.row && (!result.limitId || it.l.id === result.limitId))
                    root.selectedIndex = Math.max(0, i)
                    scrollToSelected()
                })
            }
            else if (result.type === "git_repo") { GitRepos.openTerminal(result.r); root.closeRequested(); return }
            else if (result.type === "docker_stack" || result.type === "docker_container") {
                root._enterPage("docker")
                root.dockerExpanded = result.type === "docker_stack" ? result.s.name : result.stack
                Qt.callLater(() => {
                    const i = result.type === "docker_stack"
                        ? root.devItems.findIndex(it => it.type === "stack" && it.s.name === result.s.name)
                        : root.devItems.findIndex(it => it.type === "container" && it.c.id === result.c.id)
                    root.selectedIndex = Math.max(0, i)
                    scrollToSelected()
                })
            }
            else if (result.type === "clipboard") { root.copyClipboardItem(result.line); root.closeRequested(); return }
            else if (result.type === "emoji") { root.copyEmoji(result.e); root.closeRequested(); return }
            else if (result.type === "system_item" && result.nav !== "") {
                root.page = result.nav
                root.selectedIndex = 0
                root.navStack = [{ page: "system", index: result.index }]
            }
            else if (result.type === "system_item") {
                root._pendingSystemId = result.id
                root.page = result.page
                const initIdx = root.systemSettingItems.findIndex(s => s.id === result.id)
                root.selectedIndex = initIdx >= 0 ? initIdx : 0
                Qt.callLater(() => sysListView.positionViewAtIndex(root.selectedIndex, ListView.Contain))
            }
            else if (result.type === "bar_module") { root.page = result.page; root.selectedIndex = result.index; Qt.callLater(() => scrollToSelected()) }
            root.searchQuery = ""
            root.vimSearchMode = false
            root.immediateSearch = false
        }

        function scrollToSelected() {
            const idx = root.selectedIndex
            if (root.page === "main")           mainList.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "system")     sysListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "bar")        barListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "git_repos")  gitRepoList.positionViewAtIndex(idx, ListView.Contain)
            else if (root.isDevPage)  devListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "apps")       appListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.isConnPage) connListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "vpn_country") vpnServerList.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "palette")    paletteList.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "power")      powerListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "notifications") notifListView.positionViewAtIndex(idx, ListView.Contain)
            else if (root.page === "clipboard")  clipListView.positionViewAtIndex(idx, ListView.Contain)
        }

        // ── Main page ──────────────────────────────────────────
        Item {
            width: parent.width
            height: parent.height
            x: -parent.width * keyNav.offset

            PageHeader {
                id: mainHeader
                title: "Settings"
                showBack: false
                detail: "Type to search"
            }

            ListView {
                id: mainList
                anchors { left: parent.left; right: parent.right; top: mainHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                model: root.mainItems
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                delegate: ListRow {
                    required property var modelData
                    required property int index
                    selected: root.selectedIndex === index
                    icon: modelData.icon
                    label: modelData.label
                    chevron: true
                    onClicked: { root.selectedIndex = index; keyNav.activateItem() }
                }
            }
        }

        // ── Sub-page container ─────────────────────────────────
        Item {
            width: parent.width
            height: parent.height
            x: parent.width * (1.0 - keyNav.offset)
            clip: true

            // ── Level-1 container (appearance and direct-from-main pages) ──
            Item {
                width: parent.width
                height: parent.height
                x: -parent.width * keyNav.subOffset

            // ── Applications ───────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "apps"

                PageHeader {
                    id: appsHeader
                    title: "Applications"
                    detail: root.appsList.length + " apps"
                    onBackClicked: keyNav.goBack()
                }

                EmptyState {
                    anchors.centerIn: parent
                    visible: root.appsList.length === 0
                    icon: "apps"
                    text: "Loading applications…"
                }

                ListView {
                    id: appListView
                    anchors { left: parent.left; right: parent.right; top: appsHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.appsList
                    clip: true
                    visible: root.appsList.length > 0

                    delegate: ListRow {
                        id: appRow
                        required property var modelData
                        required property int index
                        selected: root.selectedIndex === index
                        label: modelData.name
                        leading: Component {
                            Image {
                                width: 28; height: 28
                                source: root.resolveIcon(appRow.modelData.icon)
                                sourceSize: Qt.size(56, 56)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                            }
                        }
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }
                    }
                }
            }

            // ── Connections / Developer (links to their sub-pages) ──
            Item {
                anchors.fill: parent
                visible: root.hubPage !== ""

                PageHeader {
                    id: hubHeader
                    title: root.hubPage === "connections" ? "Connections" : "Developer"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: hubList
                    anchors { left: parent.left; right: parent.right; top: hubHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.hubItems
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: ListRow {
                        required property var modelData
                        required property int index
                        selected: root.selectedIndex === index
                        icon: modelData.icon
                        label: modelData.label
                        sublabel: modelData.sub
                        chevron: true
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }
                    }
                }
            }

            // ── Clipboard ─────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "clipboard"

                PageHeader {
                    id: clipHeader
                    title: "Clipboard"
                    detail: root.clipboardItems.length + " items"
                    onBackClicked: keyNav.goBack()
                }

                EmptyState {
                    anchors.centerIn: parent
                    visible: root.clipboardItems.length === 0
                    icon: "clipboard"
                    text: "Nothing copied yet"
                }

                ListView {
                    id: clipListView
                    anchors { left: parent.left; right: parent.right; top: clipHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.clipboardItems
                    clip: true
                    visible: root.clipboardItems.length > 0

                    delegate: ListRow {
                        required property var modelData
                        required property int index
                        selected: root.selectedIndex === index
                        label: modelData.preview
                        mono: true
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }
                    }
                }
            }

            // ── Notifications ──────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "notifications"

                PageHeader {
                    id: notifHeader
                    title: "Notifications"
                    detail: notifListView.count > 0 ? notifListView.count + " total" : ""
                    onBackClicked: keyNav.goBack()

                    Label {
                        visible: notifListView.count > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Clear all"
                        color: clearAllHover.hovered ? Theme.text : Theme.accent
                        font.pixelSize: Theme.textSm
                        font.weight: Font.Medium
                        HoverHandler { id: clearAllHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.clearNotificationsAnimated() }
                    }
                }

                EmptyState {
                    anchors.centerIn: parent
                    visible: notifListView.count === 0
                    icon: "bell"
                    text: "You're all caught up"
                }

                ListView {
                    id: notifListView
                    anchors { left: parent.left; right: parent.right; top: notifHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: Notifications.history
                    clip: true
                    spacing: 4
                    visible: notifListView.count > 0

                    delegate: Item {
                        id: notifDelegate
                        required property var modelData
                        required property int index

                        property bool _isClearAll: false

                        function dismiss() {
                            if (!notifExitAnim.running) {
                                _isClearAll = false
                                notifExitAnim.start()
                            }
                        }

                        function copy() {
                            Notifications.copy(modelData)
                            root.notifyClipboardCopy()
                        }

                        function animateOut(delay) {
                            _isClearAll = true
                            notifExitDelayTimer.interval = Math.max(1, delay)
                            notifExitDelayTimer.restart()
                        }

                        Timer {
                            id: notifExitDelayTimer
                            onTriggered: notifExitAnim.start()
                        }

                        SequentialAnimation {
                            id: notifExitAnim
                            ParallelAnimation {
                                NumberAnimation { target: notifDelegate; property: "x"; to: 520; duration: 220; easing.type: Easing.InCubic }
                                NumberAnimation { target: notifDelegate; property: "opacity"; to: 0; duration: 170; easing.type: Easing.InCubic }
                            }
                            ScriptAction { script: { if (!notifDelegate._isClearAll) Notifications.dismiss(notifDelegate.modelData.id) } }
                        }

                        width: notifListView.width
                        height: notifCol.implicitHeight + 24

                        Rectangle {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            radius: Theme.radiusMd
                            color: root.selectedIndex === notifDelegate.index ? Theme.selected : Theme.hover

                            Column {
                                id: notifCol
                                anchors {
                                    left: parent.left; leftMargin: 14
                                    right: copyBtn.left; rightMargin: 10
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 3

                                Row {
                                    spacing: 6
                                    Rectangle {
                                        visible: modelData.urgency === NotificationUrgency.Critical
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6; height: 6; radius: 3
                                        color: Theme.red
                                    }
                                    Label {
                                        text: modelData.appName || "Notification"
                                        color: Theme.subtext
                                        font.pixelSize: Theme.textXs
                                        font.weight: Font.Medium
                                    }
                                }

                                Label {
                                    width: parent.width
                                    text: modelData.summary || ""
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    visible: text !== ""
                                }

                                Label {
                                    width: parent.width
                                    text: modelData.body || ""
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    visible: text !== ""
                                }
                            }

                            Icon {
                                id: copyBtn
                                anchors { right: dismissBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                name: "copy"
                                size: 16
                                color: copyHover.hovered ? Theme.text : Theme.subtext
                                HoverHandler { id: copyHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: notifDelegate.copy() }
                            }

                            Icon {
                                id: dismissBtn
                                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                name: "close"
                                size: 16
                                color: dismissHover.hovered ? Theme.text : Theme.subtext
                                HoverHandler { id: dismissHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: notifDelegate.dismiss() }
                            }
                        }
                    }
                }
            }

            // ── System ────────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "system"

                PageHeader {
                    id: sysHeader
                    title: "Settings"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: sysListView
                    anchors { left: parent.left; right: parent.right; top: sysHeader.bottom; bottom: parent.bottom; bottomMargin: 8 }
                    model: root.systemSettingItems
                    clip: true
                    interactive: true
                    onCountChanged: if (root.activeSubPage === "system") Qt.callLater(() => contentY = 0)

                    delegate: Loader {
                        id: sysDelegate
                        required property var modelData
                        required property int index
                        width: sysListView.width
                        sourceComponent: modelData.type === "section" ? sysSection : sysRow

                        Component {
                            id: sysSection
                            Item {
                                width: sysListView.width
                                height: 40
                                SectionLabel {
                                    anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 6 }
                                    text: sysDelegate.modelData.label
                                }
                            }
                        }

                        Component {
                            id: sysRow
                            ListRow {
                                id: row
                                readonly property var entry: sysDelegate.modelData
                                readonly property string kind: entry.type
                                width: sysListView.width
                                selected: root.selectedIndex === sysDelegate.index
                                label: entry.label
                                sublabel: entry.sub || ""
                                chevron: kind === "nav"
                                onClicked: {
                                    root.selectedIndex = sysDelegate.index
                                    if (kind === "nav") keyNav.navigateTo(entry.page)
                                    else if (root.systemToggleState(entry) !== undefined) root.toggleSystemItem(entry)
                                }

                                // Monitor scale chips
                                Row {
                                    visible: row.kind === "scale"
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4
                                    opacity: row.entry.monitor && row.entry.monitor.enabled ? 1.0 : 0.4

                                    Repeater {
                                        model: root.monitorScales
                                        delegate: Rectangle {
                                            id: scaleChip
                                            required property var modelData
                                            readonly property bool active: row.entry.monitor
                                                ? Math.abs(row.entry.monitor.scale - modelData) < 0.01 : false
                                            width: 42; height: 26; radius: Theme.radiusSm
                                            color: active ? Theme.accent : chipHover.hovered ? Theme.selected : Theme.hover

                                            Label {
                                                anchors.centerIn: parent
                                                text: scaleChip.modelData + "×"
                                                color: scaleChip.active ? Theme.base : Theme.subtext
                                                font.pixelSize: Theme.textXs
                                                font.weight: Font.Medium
                                            }

                                            TapHandler {
                                                enabled: !!(row.entry.monitor && row.entry.monitor.enabled)
                                                onTapped: {
                                                    root.selectedIndex = sysDelegate.index
                                                    root.setMonitorScale(row.entry.monitor, scaleChip.modelData)
                                                }
                                            }
                                            HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                                        }
                                    }
                                }

                                // Value + slider for pointer speed, scroll speed and text size
                                Row {
                                    id: rangeRow
                                    readonly property var range: root.sysRanges[row.kind] || null
                                    visible: range !== null
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12

                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 44
                                        horizontalAlignment: Text.AlignRight
                                        text: rangeRow.range ? root.sysRangeValue(row.kind).toFixed(rangeRow.range.decimals) + rangeRow.range.suffix : ""
                                        color: Theme.subtext
                                        font.pixelSize: Theme.textSm
                                    }

                                    Slider {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 120
                                        value: rangeRow.range
                                            ? (root.sysRangeValue(row.kind) - rangeRow.range.min) / (rangeRow.range.max - rangeRow.range.min) : 0
                                        onMoved: v => {
                                            root.selectedIndex = sysDelegate.index
                                            root.setSysRange(row.kind, rangeRow.range.min + v * (rangeRow.range.max - rangeRow.range.min))
                                        }
                                    }
                                }

                                Toggle {
                                    readonly property var isOn: root.systemToggleState(row.entry)
                                    // The last enabled monitor can't be switched off
                                    readonly property bool locked: row.kind === "monitor_toggle" && isOn
                                        && root.systemMonitors.filter(m => m.enabled).length <= 1
                                    visible: isOn !== undefined
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: !!isOn
                                    interactive: !locked
                                    opacity: locked ? 0.4 : 1.0
                                    onToggled: { root.selectedIndex = sysDelegate.index; root.toggleSystemItem(row.entry) }
                                }
                            }
                        }
                    }
                }
            }

            // ── Power ─────────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "power"

                PageHeader {
                    id: powerHeader
                    title: "Power"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: powerListView
                    anchors { left: parent.left; right: parent.right; top: powerHeader.bottom; bottom: parent.bottom; topMargin: 8 }
                    model: root.powerItems
                    clip: true
                    interactive: false

                    delegate: ListRow {
                        required property var modelData
                        required property int index
                        selected: root.selectedIndex === index
                        icon: modelData.icon
                        iconColor: modelData.destructive ? Theme.red : Theme.subtext
                        label: modelData.label
                        labelColor: modelData.destructive ? Theme.red : Theme.text
                        onClicked: { root.selectedIndex = index; root.runPowerAction(modelData) }
                    }
                }
            }

            // ── Emoji picker ───────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "emoji"

                PageHeader {
                    id: emojiHeader
                    title: "Emoji"
                    detail: "Type to search"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: emojiListView
                    anchors { left: parent.left; right: parent.right; top: emojiHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.emojiList
                    clip: true

                    delegate: ListRow {
                        id: emojiRow
                        required property var modelData
                        required property int index
                        selected: root.selectedIndex === index
                        label: modelData.n.charAt(0).toUpperCase() + modelData.n.slice(1)
                        leading: Component {
                            Text {
                                width: 28
                                text: emojiRow.modelData.e
                                font.pixelSize: 20
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: emojiRow.selected
                            text: "Copy"
                            color: Theme.subtext
                            font.pixelSize: Theme.textSm
                        }
                    }
                }
            }

            }

            // ── Level-2 container (appearance and Connections / Developer sub-pages) ──
            Item {
                width: parent.width
                height: parent.height
                x: parent.width * (1.0 - keyNav.subOffset) - parent.width * keyNav.sub2Offset

            // ── Wi-Fi / Bluetooth / VPN (one list, root.connSection) ──
            Item {
                id: connPage
                anchors.fill: parent
                visible: ["wifi", "bluetooth", "vpn", "bt_device", "vpn_country"].includes(root.activeSubPage)

                // Wi-Fi password or VPN sign-in prompt, in place of the list
                readonly property bool vpnPrompt: root.connSection === "vpn" && root.vpnPromptMode
                readonly property bool prompting: root.wifiPasswordMode || vpnPrompt
                readonly property string promptStage: vpnPrompt ? root.vpnPromptStage : "password"
                readonly property bool promptTakesText: !vpnPrompt || root.vpnPromptTakesText
                readonly property string promptInput: vpnPrompt ? root.vpnInput : root.wifiPasswordInput
                readonly property bool promptMasked: promptStage === "password" || promptStage === "pin"
                readonly property string promptError: vpnPrompt ? ProtonVpn.signinError : root.wifiError

                PageHeader {
                    id: connHeader
                    title: root.connSection === "wifi" ? "Wi-Fi" : root.connSection === "vpn" ? "VPN" : "Bluetooth"
                    detail: root.connSection === "wifi"
                          ? (root.wifiScanning ? "Scanning…"
                             : root.wifiNetworks.find(n => n.inUse) ? "Connected to " + root.wifiNetworks.find(n => n.inUse).ssid
                             : "Not connected")
                          : root.connSection === "vpn"
                          ? (ProtonVpn.busy === "connect" ? "Connecting…"
                             : ProtonVpn.busy === "disconnect" ? "Disconnecting…"
                             : ProtonVpn.busy === "signout" ? "Signing out…"
                             : ProtonVpn.connected ? "Connected to " + ProtonVpn.server
                             : ProtonVpn.signedIn ? "Disconnected" : "Proton VPN")
                          : (!root.btEnabled ? "Off"
                             : root.btScanning ? "Scanning…"
                             : root.btPaired.filter(d => d.connected).length + " connected")
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: connListView
                    anchors { left: parent.left; right: parent.right; top: connHeader.bottom; bottom: connHint.top; topMargin: 8 }
                    model: root.connItems
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    visible: !connPage.prompting

                    delegate: Loader {
                        id: connDelegate
                        required property var modelData
                        required property int index
                        width: connListView.width
                        sourceComponent: modelData.type === "section" ? connSection
                                       : modelData.type === "wifi" ? connWifiRow
                                       : modelData.type.startsWith("vpn_") ? connVpnRow
                                       : connBtRow

                        Component {
                            id: connVpnRow
                            ListRow {
                                id: vpnRow
                                readonly property var entry: connDelegate.modelData
                                readonly property string kind: entry.type
                                readonly property bool here: kind === "vpn_country" && root.vpnCountry === entry.code
                                readonly property bool pending: kind === "vpn_country" && ProtonVpn.busy === "connect"
                                                                && ProtonVpn.connectingTo === entry.code
                                width: connListView.width
                                selected: root.selectedIndex === connDelegate.index
                                icon: kind === "vpn_toggle" ? (ProtonVpn.connected ? "shieldLock" : "shieldOff")
                                    : kind === "vpn_signout" ? "logout"
                                    : kind === "vpn_signin" ? "account"
                                    : "web"
                                iconColor: (kind === "vpn_toggle" && ProtonVpn.connected) || here ? Theme.accent : Theme.subtext
                                label: kind === "vpn_country" ? entry.name : entry.label
                                sublabel: kind === "vpn_toggle"
                                            ? (ProtonVpn.busy === "connect" ? "Connecting…"
                                               : ProtonVpn.busy === "disconnect" ? "Disconnecting…"
                                               : ProtonVpn.connected ? ProtonVpn.server + " · " + ProtonVpn.location
                                                 + (ProtonVpn.load >= 0 ? " · " + ProtonVpn.load + "% load" : "")
                                               : "Off · Enter connects to the fastest server")
                                        : kind === "vpn_signout" ? ProtonVpn.account
                                        : kind === "vpn_signin" ? "With your Proton account"
                                        : pending ? "Connecting…"
                                        : here ? "Connected · " + ProtonVpn.server
                                        : ""
                                onClicked: { root.selectedIndex = connDelegate.index; root.vpnActivateItem(entry) }

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: vpnRow.kind === "vpn_country"
                                    text: vpnRow.entry.code ?? ""
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }

                                Icon {
                                    visible: vpnRow.kind === "vpn_country"
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "chevronRight"
                                    size: 16
                                    color: Theme.subtext
                                }

                                Toggle {
                                    visible: vpnRow.kind === "vpn_toggle"
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: ProtonVpn.connected
                                    onToggled: { root.selectedIndex = connDelegate.index; root.vpnActivateItem(vpnRow.entry) }
                                }
                            }
                        }

                        Component {
                            id: connSection
                            Item {
                                width: connListView.width
                                height: connDelegate.modelData.note ? 32 : 40
                                SectionLabel {
                                    visible: !connDelegate.modelData.note
                                    anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 6 }
                                    text: connDelegate.modelData.label
                                }
                                Label {
                                    visible: !!connDelegate.modelData.note
                                    anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                                    text: connDelegate.modelData.label
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }
                            }
                        }

                        Component {
                            id: connWifiRow
                            ListRow {
                                id: wifiRow
                                readonly property var net: connDelegate.modelData.net
                                width: connListView.width
                                selected: root.selectedIndex === connDelegate.index
                                icon: "wifi"
                                iconColor: net.inUse ? Theme.accent : Theme.subtext
                                label: net.ssid
                                sublabel: net.inUse ? "Connected"
                                        : net.known ? "Saved"
                                        : net.security !== "" ? "Secured" : "Open"
                                onClicked: { root.selectedIndex = connDelegate.index; keyNav.activateItem() }

                                Row {
                                    id: wifiBars
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    readonly property int level: wifiRow.net.signal >= 75 ? 4 : wifiRow.net.signal >= 50 ? 3 : wifiRow.net.signal >= 25 ? 2 : 1
                                    readonly property bool inUse: wifiRow.net.inUse
                                    Repeater {
                                        model: 4
                                        Rectangle {
                                            required property int index
                                            anchors.bottom: parent.bottom
                                            width: 3
                                            height: 4 + index * 3
                                            radius: 1
                                            color: index < wifiBars.level ? (wifiBars.inUse ? Theme.accent : Theme.text) : Theme.track
                                        }
                                    }
                                }
                            }
                        }

                        Component {
                            id: connBtRow
                            ListRow {
                                id: row
                                readonly property var entry: connDelegate.modelData
                                readonly property string kind: entry.type
                                readonly property var dev: entry.dev ?? null
                                readonly property bool busy: dev !== null && (dev.pairing
                                    || dev.state === BluetoothDeviceState.Connecting
                                    || dev.state === BluetoothDeviceState.Disconnecting)
                                width: connListView.width
                                selected: root.selectedIndex === connDelegate.index
                                icon: kind === "bt_power" ? (root.btEnabled ? "bluetooth" : "bluetoothOff")
                                    : kind === "bt_scan" ? "radar"
                                    : kind === "bt_discoverable" ? "eye"
                                    : Theme.deviceIcon(dev.icon)
                                iconColor: dev && dev.connected ? Theme.accent : Theme.subtext
                                label: dev ? dev.name : entry.label
                                sublabel: kind === "bt_power"
                                            ? (root.btAdapter.state === BluetoothAdapterState.Blocked ? "Blocked by rfkill"
                                               : root.btEnabled ? root.btAdapter.name : "Off")
                                        : kind === "bt_scan" ? (root.btScanning ? "Searching…" : "Find new devices to pair")
                                        : kind === "bt_discoverable" ? (root.btAdapter.discoverable ? "Shown as " + root.btAdapter.name : "Hidden")
                                        : dev.pairing ? "Pairing…"
                                        : dev.state === BluetoothDeviceState.Connecting ? "Connecting…"
                                        : dev.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                                        : dev.connected ? "Connected"
                                        : dev.paired ? "Paired"
                                        : "Available"
                                onClicked: { root.selectedIndex = connDelegate.index; root.btActivateItem(entry) }

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: row.selected && row.kind === "bt_device" && !row.busy
                                    text: !row.dev ? ""
                                        : !row.dev.paired ? "Pair"
                                        : row.dev.connected ? "Disconnect" : "Connect"
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }

                                Row {
                                    readonly property bool pods: LibrePods.matches(row.dev)
                                    readonly property int lowest: pods ? LibrePods.lowest
                                                                : row.dev && row.dev.batteryAvailable ? Math.round(row.dev.battery * 100) : -1
                                    visible: lowest >= 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "battery"
                                        size: 14
                                        color: parent.lowest < 20 ? Theme.red : Theme.subtext
                                    }
                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: parent.pods ? LibrePods.summary : parent.lowest + "%"
                                        font.pixelSize: Theme.textSm
                                    }
                                }

                                Icon {
                                    visible: row.dev !== null && (row.dev.paired || row.dev.connected)
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "chevronRight"
                                    size: 16
                                    color: chevronHover.hovered ? Theme.text : Theme.subtext
                                    HoverHandler { id: chevronHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.btOpenDetail(row.dev) }
                                }

                                Toggle {
                                    visible: row.kind !== "bt_device"
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: row.kind === "bt_power" ? root.btEnabled
                                           : row.kind === "bt_scan" ? root.btScanning
                                           : row.kind === "bt_discoverable" ? root.btAdapter.discoverable
                                           : false
                                    onToggled: { root.selectedIndex = connDelegate.index; root.btActivateItem(row.entry) }
                                }
                            }
                        }
                    }
                }

                Label {
                    id: connHint
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 20; rightMargin: 20 }
                    height: visible ? 36 : 0
                    visible: !connPage.prompting
                    readonly property string error: root.connSection === "vpn" ? ProtonVpn.error : root.btError || root.wifiError
                    text: error !== "" ? error
                        : root.connSection === "wifi" ? "Enter to connect · R to rescan · Del to forget"
                        : root.connSection === "vpn" ? (ProtonVpn.signedIn ? "Enter on a country for its servers · R to refresh" : "Enter to sign in")
                        : "Enter to connect · → device details · R to scan · Del to forget"
                    color: error !== "" ? Theme.red : Theme.subtext
                    font.pixelSize: Theme.textXs
                    elide: Text.ElideRight
                }

                // Wi-Fi password / VPN sign-in prompt
                Item {
                    anchors { left: parent.left; right: parent.right; top: connHeader.bottom; bottom: parent.bottom }
                    visible: connPage.prompting

                    Column {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 32; rightMargin: 32 }
                        spacing: 6

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: connPage.vpnPrompt ? "Proton VPN"
                                : root.wifiPendingNetwork ? root.wifiPendingNetwork.ssid : ""
                            font.pixelSize: Theme.textLg
                            font.weight: Font.DemiBold
                        }

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: !connPage.vpnPrompt ? "Enter the network password"
                                : connPage.promptStage === "username" ? "Enter your Proton account username"
                                : connPage.promptStage === "password" ? "Password for " + root.vpnUsername
                                : connPage.promptStage === "code" ? "Enter the code from your authenticator app"
                                : connPage.promptStage === "pin" ? "Enter your security key PIN"
                                : connPage.promptStage === "touch" ? "Touch your security key"
                                : connPage.promptStage === "insert" ? "Insert your security key, then press Enter"
                                : "Signing in…"
                            color: Theme.subtext
                            font.pixelSize: Theme.textSm
                        }

                        Item { width: 1; height: 12 }

                        Rectangle {
                            visible: connPage.promptTakesText
                            width: parent.width
                            height: 42
                            radius: Theme.radiusMd
                            color: Theme.hover
                            border.width: 1
                            border.color: Theme.accent

                            Row {
                                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                spacing: 1

                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: connPage.promptMasked ? "•".repeat(connPage.promptInput.length) : connPage.promptInput
                                    font.pixelSize: Theme.textMd
                                }

                                Rectangle {
                                    width: 2; height: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: Theme.accent
                                    visible: wifiCursorBlink.blinkOn
                                }
                            }

                            Label {
                                anchors { left: parent.left; leftMargin: 17; verticalCenter: parent.verticalCenter }
                                visible: connPage.promptInput === ""
                                text: connPage.promptStage === "username" ? "Username"
                                    : connPage.promptStage === "code" ? "6-digit code"
                                    : connPage.promptStage === "pin" ? "PIN"
                                    : "Password"
                                color: Theme.subtext
                            }
                        }

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            visible: connPage.promptError !== ""
                            text: connPage.promptError
                            color: Theme.red
                            font.pixelSize: Theme.textSm
                            elide: Text.ElideRight
                        }

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            visible: connPage.vpnPrompt
                            text: connPage.promptStage === "touch" ? "Tab to use an authenticator code instead · Esc to cancel"
                                : connPage.promptStage === "working" ? "Esc to cancel"
                                : "Enter to continue · Esc to cancel"
                            color: Theme.subtext
                            font.pixelSize: Theme.textXs
                        }
                    }
                }

                Timer {
                    id: wifiCursorBlink
                    property bool blinkOn: true
                    interval: 530
                    repeat: true
                    running: connPage.prompting
                    onTriggered: blinkOn = !blinkOn
                    onRunningChanged: if (!running) blinkOn = true
                }
            }

            // ── Git / Docker / Claude (one list, root.devSection) ──
            Item {
                anchors.fill: parent
                visible: ["git", "docker", "claude", "git_repos"].includes(root.activeSubPage)

                PageHeader {
                    id: devHeader
                    title: root.devSection === "git" ? "Git" : root.devSection === "docker" ? "Docker" : "Claude usage"
                    detail: root.devSection === "git"
                          ? (GitRepos.fetching ? "Fetching…"
                             : GitRepos.attentionCount === 0 ? "Repos clean"
                             : GitRepos.attentionCount + " repos need attention")
                          : root.devSection === "docker"
                          ? (DockerStatus.available ? DockerStatus.runningStacks + " of " + DockerStatus.composeStacks.length + " stacks up · "
                                                      + DockerStatus.runningContainers + " containers running"
                                                    : "Not reachable")
                          : (ClaudeUsage.plan ? ClaudeUsage.plan.charAt(0).toUpperCase() + ClaudeUsage.plan.slice(1) + " plan" : "")
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: devListView
                    anchors { left: parent.left; right: parent.right; top: devHeader.bottom; bottom: devHint.top; topMargin: 8 }
                    model: root.devItems
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Loader {
                        id: devDelegate
                        required property var modelData
                        required property int index
                        width: devListView.width
                        sourceComponent: modelData.type === "section" ? devSection : devRowComp

                        Component {
                            id: devSection
                            Item {
                                width: devListView.width
                                height: devDelegate.modelData.note ? 32 : 40
                                SectionLabel {
                                    visible: !devDelegate.modelData.note
                                    anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 6 }
                                    text: devDelegate.modelData.label
                                }
                                Label {
                                    visible: !!devDelegate.modelData.note
                                    anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                                    text: devDelegate.modelData.label
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }
                            }
                        }

                        Component {
                            id: devRowComp
                            ListRow {
                                id: devRow
                                readonly property var modelData: devDelegate.modelData
                                readonly property string kind: modelData.type
                                readonly property var r: modelData.r ?? null
                                readonly property var st: modelData.s ?? null
                                readonly property var c: modelData.c ?? null
                                readonly property var l: modelData.l ?? null
                                readonly property bool isDocker: kind === "stack" || kind === "stack_action" || kind === "container"
                                readonly property bool busy: kind === "container" ? DockerStatus.isPending(c.id)
                                                           : st ? DockerStatus.isPending(st.name) : false
                                width: devListView.width
                                selected: root.selectedIndex === devDelegate.index
                                icon: kind === "repo" ? "git"
                                    : kind === "stack" ? "docker"
                                    : kind === "stack_action" ? (modelData.action === "stop" ? "stop" : modelData.action === "start" ? "play" : "restart")
                                    : kind === "container" ? ""
                                    : kind === "claude_limit" ? "claude"
                                    : modelData.icon
                                iconColor: kind === "repo" ? (GitRepos.needsAttention(r) ? Theme.yellow : Theme.subtext)
                                         : kind === "stack" ? root.dockerStackColor(st)
                                         : kind === "claude_limit" && l.pct >= 70 ? ClaudeUsage.severity(l.pct)
                                         : Theme.subtext
                                leading: kind === "container" ? containerDot : null
                                label: kind === "repo" ? r.name
                                     : kind === "stack" ? st.name
                                     : kind === "stack_action" ? (modelData.action === "stop" ? "Stop stack" : modelData.action === "start" ? "Start stack" : "Restart stack")
                                     : kind === "container" ? (c.service || c.name)
                                     : kind === "claude_limit" ? l.label
                                     : modelData.label
                                labelColor: kind === "stack" && DockerStatus.running(st) === 0 ? Theme.subtext
                                          : kind === "container" && c.state !== "running" ? Theme.subtext
                                          : Theme.text
                                sublabel: kind === "repo" ? r.branch + (r.upstream ? "" : " · no upstream")
                                        : kind === "stack" ? st.dir
                                        : kind === "git_fetch" && GitRepos.fetching ? "Fetching…"
                                        : kind === "claude_refresh" && ClaudeUsage.source !== ""
                                            ? "Updated " + ClaudeUsage.ago(ClaudeUsage.updated)
                                              + (ClaudeUsage.source === "statusline" ? " from Claude Code" : "")
                                        : kind === "claude_limit" ? ClaudeUsage.resetsIn(l.resets_at)
                                        : ""
                                chevron: kind === "git_choose"
                                onClicked: { root.selectedIndex = devDelegate.index; keyNav.activateItem() }

                                Label {
                                    visible: !!devRow.r && devRow.r.error !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: devRow.r ? devRow.r.error : ""
                                    color: Theme.red
                                    font.pixelSize: Theme.textXs
                                }
                                Repeater {
                                    model: !devRow.r ? []
                                        : [["pencil", devRow.r.changed + devRow.r.untracked, Theme.yellow, "changed"],
                                           ["arrowUp", devRow.r.ahead, Theme.accent, "to push"],
                                           ["arrowDown", devRow.r.behind, Theme.red, "to pull"]].filter(b => b[1] > 0)
                                    Row {
                                        required property var modelData
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: parent.modelData[0]
                                            size: 14
                                            color: parent.modelData[2]
                                        }
                                        Label {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: parent.modelData[1] + " " + parent.modelData[3]
                                            color: parent.modelData[2]
                                            font.pixelSize: Theme.textSm
                                        }
                                    }
                                }
                                Icon {
                                    visible: !!devRow.r && !GitRepos.needsAttention(devRow.r) && devRow.r.error === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"
                                    size: 16
                                    color: Theme.alpha(Theme.green, 0.7)
                                }
                                Component {
                                    id: containerDot
                                    Item {
                                        width: devRow.modelData.indented ? 32 : 16
                                        height: 16
                                        Rectangle {
                                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                            width: 8; height: 8; radius: 4
                                            color: root.dockerContainerColor(devRow.c)
                                        }
                                    }
                                }

                                Label {
                                    readonly property string usage: devRow.kind === "stack" ? DockerStatus.usageText(devRow.st.containers)
                                                                  : devRow.kind === "container" && devRow.c.state === "running" ? DockerStatus.usageText([devRow.c])
                                                                  : ""
                                    visible: devRow.isDocker && !devRow.busy && usage !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: usage
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textXs
                                }
                                Label {
                                    visible: devRow.isDocker
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: devRow.busy ? "Working…"
                                        : devRow.kind === "stack" ? DockerStatus.running(devRow.st) + "/" + devRow.st.containers.length + " running"
                                        : devRow.kind === "container"
                                            ? (devRow.c.health === "unhealthy" ? "unhealthy · " : "") + devRow.c.status
                                        : ""
                                    color: devRow.kind === "container" && devRow.c.health === "unhealthy" ? Theme.red : Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }
                                Meter {
                                    visible: !!devRow.l
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 120
                                    value: devRow.l ? devRow.l.pct : 0
                                    warnAt: 70
                                    critAt: 90
                                }
                                Label {
                                    visible: !!devRow.l
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: devRow.l ? Math.round(devRow.l.pct) + "%" : ""
                                    color: devRow.l && devRow.l.pct >= 70 ? ClaudeUsage.severity(devRow.l.pct) : Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }
                                Icon {
                                    visible: devRow.kind === "stack"
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "chevronRight"
                                    size: 14
                                    color: Theme.subtext
                                    rotation: devRow.st && root.dockerExpanded === devRow.st.name ? 90 : 0
                                }
                            }
                        }
                    }
                }

                Label {
                    id: devHint
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 20; rightMargin: 20 }
                    height: visible ? 36 : 0
                    visible: root.devSection !== "claude"
                    text: root.devSection === "git" ? "Enter on a repo opens a terminal" : "Enter or → expands a stack"
                    color: Theme.subtext
                    font.pixelSize: Theme.textXs
                    elide: Text.ElideRight
                }
            }

            // ── Layout ────────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "layout"

                PageHeader {
                    id: layoutHeader
                    title: "Tiling layout"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: layoutList
                    anchors { left: parent.left; right: parent.right; top: layoutHeader.bottom; bottom: parent.bottom; topMargin: 8 }
                    model: root.layoutOptions
                    clip: true
                    interactive: false

                    delegate: ListRow {
                        id: layoutRow
                        required property var modelData
                        required property int index
                        selected: root.selectedIndex === index
                        label: modelData.label
                        sublabel: modelData.desc
                        leading: Component { LayoutGlyph { layoutId: layoutRow.modelData.id } }
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.currentLayout === layoutRow.modelData.id
                            name: "check"
                            size: 18
                            color: Theme.accent
                        }
                    }
                }
            }

            // ── Monitor Layout ──────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "monitor_layout"

                PageHeader {
                    id: monLayoutHeader
                    title: "Arrangement"
                    detail: "Arrows place · Tab next monitor · 0–9 assign workspace"
                    onBackClicked: keyNav.goBack()
                }

                Item {
                    id: monLayoutCanvas
                    anchors { left: parent.left; right: parent.right; top: monLayoutHeader.bottom; bottom: wsPanel.top; margins: 24 }

                    property real minX: root.systemMonitors.length > 0 ? root.systemMonitors.reduce((mn, m) => Math.min(mn, m.x), Infinity) : 0
                    property real minY: root.systemMonitors.length > 0 ? root.systemMonitors.reduce((mn, m) => Math.min(mn, m.y), Infinity) : 0
                    property real totalW: root.systemMonitors.length > 0 ? root.systemMonitors.reduce((max, m) => Math.max(max, m.x + m.width  / m.scale), -Infinity) - minX : 1920
                    property real totalH: root.systemMonitors.length > 0 ? root.systemMonitors.reduce((max, m) => Math.max(max, m.y + m.height / m.scale), -Infinity) - minY : 1080
                    property real monScale: Math.min(width / totalW, height / totalH, 1.0)
                    property real offsetX: (width  - totalW * monScale) / 2 - minX * monScale
                    property real offsetY: (height - totalH * monScale) / 2 - minY * monScale

                    Repeater {
                        model: root.systemMonitors
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool sel: root.selectedMonitorIdx === index

                            x: modelData.x * monLayoutCanvas.monScale + monLayoutCanvas.offsetX
                            y: modelData.y * monLayoutCanvas.monScale + monLayoutCanvas.offsetY
                            width:  (modelData.width  / modelData.scale) * monLayoutCanvas.monScale
                            height: (modelData.height / modelData.scale) * monLayoutCanvas.monScale

                            radius: Theme.radiusSm
                            color: sel ? Theme.alpha(Theme.accent, 0.18) : Theme.hover
                            border.width: sel ? 2 : 1
                            border.color: sel ? Theme.accent : Theme.hairline
                            opacity: modelData.enabled ? 1.0 : 0.4

                            TapHandler { onTapped: root.selectedMonitorIdx = index }

                            Column {
                                anchors.centerIn: parent
                                spacing: 2

                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.name
                                    font.pixelSize: Math.max(10, Math.min(14, monLayoutCanvas.monScale * 40))
                                    font.weight: Font.DemiBold
                                }

                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Math.round(modelData.width / modelData.scale) + " × " + Math.round(modelData.height / modelData.scale)
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textXs
                                }
                            }
                        }
                    }
                }

                // ── Workspace assignment panel ──────────────────
                Column {
                    id: wsPanel
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 20; rightMargin: 20; bottomMargin: 16 }
                    spacing: 8

                    SectionLabel {
                        property var selMon: root.systemMonitors[root.selectedMonitorIdx]
                        text: selMon ? "Workspaces on " + selMon.name : "Workspaces"
                    }

                    Row {
                        id: wsChipRow
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: 10
                            delegate: Rectangle {
                                required property int index
                                property string ws: String(index + 1)
                                property var rule: root.workspaceRules.find(r => r.workspace === ws) || null
                                property var selMon: root.systemMonitors[root.selectedMonitorIdx]
                                property bool onSelectedMon: !!(rule && selMon && rule.monitor === selMon.name)

                                width: (wsChipRow.width - 9 * wsChipRow.spacing) / 10
                                height: 40
                                radius: Theme.radiusSm
                                color: onSelectedMon ? Theme.accent : Theme.hover

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1

                                    Label {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: ws
                                        color: onSelectedMon ? Theme.base : Theme.text
                                        font.weight: Font.Medium
                                    }

                                    Label {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        visible: !!rule && !onSelectedMon
                                        text: rule ? rule.monitor : ""
                                        color: Theme.subtext
                                        font.pixelSize: 9
                                        width: Math.min(implicitWidth, wsChipRow.width / 10 - 4)
                                        elide: Text.ElideRight
                                    }
                                }

                                TapHandler {
                                    onTapped: { if (selMon) root.setWorkspaceMonitor(ws, selMon.name) }
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                            }
                        }
                    }
                }
            }

            // ── Palette ────────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "palette"

                PageHeader {
                    id: paletteHeader
                    title: "Color palette"
                    detail: Theme.name === "custom" ? "From wallpaper" : ""
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: paletteList
                    anchors { left: parent.left; right: parent.right; top: paletteHeader.bottom; bottom: parent.bottom; bottomMargin: 8 }
                    model: root.paletteOptions
                    clip: true
                    interactive: false

                    delegate: Loader {
                        id: paletteDelegate
                        required property var modelData
                        required property int index
                        width: paletteList.width
                        sourceComponent: modelData.type === "section" ? paletteSection : paletteRow

                        Component {
                            id: paletteSection
                            Item {
                                width: paletteList.width
                                height: 36
                                SectionLabel {
                                    anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 6 }
                                    text: paletteDelegate.modelData.label
                                }
                            }
                        }

                        Component {
                            id: paletteRow
                            ListRow {
                                width: paletteList.width
                                height: 40
                                selected: root.selectedIndex === paletteDelegate.index
                                label: paletteDelegate.modelData.label
                                onClicked: {
                                    root.selectedIndex = paletteDelegate.index
                                    Theme.name = paletteDelegate.modelData.id
                                }

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: Theme.name === paletteDelegate.modelData.id
                                    name: "check"
                                    size: 16
                                    color: Theme.accent
                                }

                                Swatches { anchors.verticalCenter: parent.verticalCenter; colors: paletteDelegate.modelData.swatches }
                            }
                        }
                    }
                }
            }

            // ── Bar ───────────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "bar"

                PageHeader {
                    id: barHeader
                    title: "Bar layout"
                    detail: "Enter cycles position"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: barListView
                    anchors { left: parent.left; right: parent.right; top: barHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.barModules
                    clip: true

                    delegate: ListRow {
                        id: barRow
                        required property var modelData
                        required property int index
                        readonly property string pos: modelData.toggle ? (Theme[modelData.id] ? "on" : "disabled")
                                                                       : Theme[modelData.id] || "disabled"
                        selected: root.selectedIndex === index
                        label: modelData.label
                        labelColor: pos === "disabled" ? Theme.subtext : Theme.text
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }

                        // Usage modules' "only when busy" rows: an on/off switch
                        Toggle {
                            visible: barRow.modelData.toggle === true
                            anchors.verticalCenter: parent.verticalCenter
                            checked: visible && Theme[barRow.modelData.id] === true
                            onToggled: { root.selectedIndex = barRow.index; keyNav.activateItem() }
                        }

                        // Segmented control: left · center · right · off
                        Rectangle {
                            visible: !barRow.modelData.toggle
                            anchors.verticalCenter: parent.verticalCenter
                            width: 200
                            height: 28
                            radius: Theme.radiusSm + 2
                            color: Theme.hover

                            readonly property var options: ["left", "center", "right", "disabled"]
                            readonly property int idx: Math.max(0, options.indexOf(barRow.pos))

                            Rectangle {
                                width: (parent.width - 4) / 4
                                height: parent.height - 4
                                y: 2
                                x: 2 + parent.idx * width
                                radius: Theme.radiusSm
                                color: barRow.pos === "disabled" ? Theme.selected : Theme.accent
                                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }

                            Row {
                                x: 2
                                anchors.verticalCenter: parent.verticalCenter
                                Repeater {
                                    model: ["Left", "Center", "Right", "Off"]
                                    Label {
                                        required property string modelData
                                        required property int index
                                        width: 49
                                        horizontalAlignment: Text.AlignHCenter
                                        text: modelData
                                        color: index === parent.parent.idx && barRow.pos !== "disabled" ? Theme.base : Theme.subtext
                                        font.pixelSize: Theme.textXs
                                        font.weight: Font.Medium
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    root.selectedIndex = barRow.index
                                    Theme[barRow.modelData.id] = parent.options[Math.min(3, Math.floor(mouse.x / width * 4))]
                                }
                            }
                        }
                    }
                }
            }

            // ── Wallpaper Tags ────────────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "wallpapers"

                PageHeader {
                    id: wpTagsHeader
                    title: "Wallpaper tags"
                    detail: root.wpTagged + " of " + root.wpTotal + " tagged"
                    onBackClicked: keyNav.goBack()
                }

                Column {
                    id: wpTagsColumn
                    anchors { left: parent.left; right: parent.right; top: wpTagsHeader.bottom; topMargin: 8 }

                    ListRow {
                        selected: root.selectedIndex === 0
                        label: "Minimum category size"
                        sublabel: "Tags with fewer wallpapers are hidden in the picker"
                        onClicked: root.selectedIndex = 0
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "‹  " + root.wpMinCat + "  ›"
                            color: Theme.subtext
                        }
                    }

                    ListRow {
                        selected: root.selectedIndex === 1
                        label: "Tag hints"
                        sublabel: root.wpHintsEditMode ? root.wpHintsInput + "▏"
                                : root.wpTagHints !== "" ? root.wpTagHints : "None · Enter to edit"
                        onClicked: { root.selectedIndex = 1; keyNav.activateItem() }
                    }

                    ListRow {
                        selected: root.selectedIndex === 2
                        label: "Vision model"
                        onClicked: root.selectedIndex = 2
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.wpOllamaOk ? "‹  " + root.wpVisionModel + "  ›" : "Unavailable"
                            color: root.wpOllamaOk ? Theme.subtext : Theme.red
                            font.pixelSize: Theme.textSm
                        }
                    }

                    ListRow {
                        selected: root.selectedIndex === 3
                        label: "Text model"
                        onClicked: root.selectedIndex = 3
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.wpOllamaOk ? "‹  " + root.wpTextModel + "  ›" : "Unavailable"
                            color: root.wpOllamaOk ? Theme.subtext : Theme.red
                            font.pixelSize: Theme.textSm
                        }
                    }

                    ListRow {
                        selected: root.selectedIndex === 4
                        label: "Retag all wallpapers"
                        sublabel: root.wpOllamaOk ? "Uses the local Ollama models above" : "Ollama is not running"
                        onClicked: { root.selectedIndex = 4; keyNav.activateItem() }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.wpTagging ? "Tagging…" : "Start"
                            color: root.wpTagging ? Theme.accent : Theme.subtext
                            font.pixelSize: Theme.textSm
                        }
                    }

                    ListRow {
                        selected: root.selectedIndex === 5
                        label: "Generate thumbnails"
                        onClicked: { root.selectedIndex = 5; keyNav.activateItem() }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.wpGenThumb ? "Generating…" : "Start"
                            color: root.wpGenThumb ? Theme.accent : Theme.subtext
                            font.pixelSize: Theme.textSm
                        }
                    }
                }
            }

            }

            // ── Level-3 container (pages below a level-2 page) ──
            Item {
                width: parent.width
                height: parent.height
                x: parent.width * (1.0 - keyNav.sub2Offset)

            // ── VPN country: fastest, then each server ────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "vpn_country"

                PageHeader {
                    id: vpnServerHeader
                    title: root.vpnDetailCountry ? root.vpnDetailCountry.name : ""
                    detail: ProtonVpn.busy === "connect" ? "Connecting…"
                          : ProtonVpn.busy === "disconnect" ? "Disconnecting…"
                          : root.vpnDetailCountry && root.vpnCountry === root.vpnDetailCountry.code ? "Connected to " + ProtonVpn.server
                          : ProtonVpn.servers.length > 0 ? ProtonVpn.servers.filter(sv => sv.online).length + " servers online"
                          : ""
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: vpnServerList
                    anchors { left: parent.left; right: parent.right; top: vpnServerHeader.bottom; bottom: vpnServerHint.top; topMargin: 8 }
                    model: root.vpnServerItems
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Loader {
                        id: vpnsDelegate
                        required property var modelData
                        required property int index
                        width: vpnServerList.width
                        sourceComponent: modelData.type === "section" ? vpnsSection : vpnsRow

                        Component {
                            id: vpnsSection
                            Item {
                                width: vpnServerList.width
                                height: vpnsDelegate.modelData.note ? 32 : 40
                                SectionLabel {
                                    visible: !vpnsDelegate.modelData.note
                                    anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 6 }
                                    text: vpnsDelegate.modelData.label
                                }
                                Label {
                                    visible: !!vpnsDelegate.modelData.note
                                    anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                                    text: vpnsDelegate.modelData.label
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }
                            }
                        }

                        Component {
                            id: vpnsRow
                            ListRow {
                                id: srvRow
                                readonly property var sv: vpnsDelegate.modelData.s ?? null
                                readonly property bool fastest: vpnsDelegate.modelData.type === "vpns_fastest"
                                readonly property bool here: sv !== null && ProtonVpn.connected && ProtonVpn.server === sv.name
                                readonly property bool pending: ProtonVpn.busy === "connect"
                                    && ProtonVpn.connectingTo === (fastest ? root.vpnDetailCountry.code : sv.name)
                                width: vpnServerList.width
                                selected: root.selectedIndex === vpnsDelegate.index
                                icon: fastest ? "radar" : here ? "shieldLock" : "vpn"
                                iconColor: here || (fastest && root.vpnCountry === root.vpnDetailCountry.code) ? Theme.accent : Theme.subtext
                                label: fastest ? "Fastest server in " + root.vpnDetailCountry.name : sv.name
                                labelColor: sv && !sv.online ? Theme.subtext : Theme.text
                                sublabel: pending ? "Connecting…"
                                        : fastest ? "Picks the best server by load and distance"
                                        : [sv.city,
                                           sv.entry !== root.vpnDetailCountry.code ? "via " + sv.entry : "",
                                           !sv.online ? "Maintenance" : here ? "Connected" : ""].filter(t => t).join(" · ")
                                onClicked: { root.selectedIndex = vpnsDelegate.index; root.vpnActivateServerItem(vpnsDelegate.modelData) }

                                // Feature tags
                                Repeater {
                                    model: !srvRow.sv ? []
                                         : srvRow.sv.features.concat(srvRow.sv.tier === 0 ? ["free"] : [])
                                    Rectangle {
                                        required property var modelData
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: tagLabel.implicitWidth + 10
                                        height: 18
                                        radius: Theme.radiusSm
                                        color: Theme.hover
                                        Label {
                                            id: tagLabel
                                            anchors.centerIn: parent
                                            text: ({ "p2p": "P2P", "tor": "Tor", "streaming": "Streaming",
                                                     "secure-core": "Secure Core", "free": "Free" })[parent.modelData] ?? parent.modelData
                                            color: Theme.subtext
                                            font.pixelSize: Theme.textXs
                                        }
                                    }
                                }

                                // Load
                                Item {
                                    visible: !!srvRow.sv && srvRow.sv.online && srvRow.sv.load >= 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 84
                                    height: 18
                                    Meter {
                                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                        width: 44
                                        value: srvRow.sv ? srvRow.sv.load : 0
                                        fillColor: Theme.green
                                        warnAt: 70
                                        critAt: 90
                                        duration: 0
                                    }
                                    Label {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        text: srvRow.sv ? srvRow.sv.load + "%" : ""
                                        color: Theme.subtext
                                        font.pixelSize: Theme.textSm
                                    }
                                }
                            }
                        }
                    }
                }

                Label {
                    id: vpnServerHint
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 20; rightMargin: 20 }
                    height: 36
                    text: ProtonVpn.error !== "" ? ProtonVpn.error : "Enter to connect · R to reload"
                    color: ProtonVpn.error !== "" ? Theme.red : Theme.subtext
                    font.pixelSize: Theme.textXs
                    elide: Text.ElideRight
                }
            }

            // ── Bluetooth device ──────────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "bt_device"

                readonly property var dev: root.btDetailDev

                PageHeader {
                    id: btDetailHeader
                    title: parent.dev ? parent.dev.name : ""
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: btDetailList
                    anchors { left: parent.left; right: parent.right; top: btDetailHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.btDetailItems
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Loader {
                        id: btdDelegate
                        required property var modelData
                        required property int index
                        width: btDetailList.width
                        sourceComponent: modelData.battery ? btdBattery : modelData.type === "section" ? btdSection : btdRow

                        Component {
                            id: btdBattery
                            Column {
                                width: btDetailList.width
                                topPadding: 16
                                bottomPadding: 4
                                spacing: 10

                                SectionLabel {
                                    x: 20
                                    text: btdDelegate.modelData.label
                                }

                                Repeater {
                                    model: btdDelegate.modelData.battery
                                    Item {
                                        required property var modelData
                                        x: 20
                                        width: btDetailList.width - 40
                                        height: 18

                                        Label {
                                            id: partLabel
                                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                            width: 84
                                            text: modelData.label
                                            color: Theme.subtext
                                            font.pixelSize: Theme.textSm
                                        }
                                        Meter {
                                            anchors { left: partLabel.right; right: partValue.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                            value: modelData.level
                                            fillColor: Theme.green
                                            invertThresholds: true
                                            warnAt: 30
                                            critAt: 15
                                        }
                                        Label {
                                            id: partValue
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            width: 36
                                            horizontalAlignment: Text.AlignRight
                                            text: modelData.level + "%"
                                            font.pixelSize: Theme.textSm
                                        }
                                    }
                                }
                            }
                        }

                        Component {
                            id: btdSection
                            Item {
                                width: btDetailList.width
                                height: 40
                                SectionLabel {
                                    anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 6 }
                                    text: btdDelegate.modelData.label
                                }
                            }
                        }

                        Component {
                            id: btdRow
                            ListRow {
                                id: drow
                                readonly property var entry: btdDelegate.modelData
                                readonly property string kind: entry.type
                                readonly property var dev: root.btDetailDev
                                readonly property bool isOutput: root.btDetailSink !== null && Pipewire.defaultAudioSink === root.btDetailSink
                                readonly property bool isProfile: kind === "btd_profile" && root.btDetailCard !== null
                                                                  && root.btDetailCard.active === entry.profile.id
                                width: btDetailList.width
                                selected: root.selectedIndex === btdDelegate.index
                                icon: kind === "btd_connect" ? Theme.deviceIcon(dev ? dev.icon : "")
                                    : kind === "btd_output" ? "speaker"
                                    : kind === "btd_profile" ? (entry.profile.hifi ? "headphones" : "headset")
                                    : kind === "btd_trusted" ? "shieldCheck"
                                    : kind === "btd_blocked" ? "close"
                                    : "trash"
                                iconColor: kind === "btd_forget" ? Theme.red
                                         : kind === "btd_connect" && dev && dev.connected ? Theme.accent
                                         : Theme.subtext
                                label: kind === "btd_connect" ? (!dev ? ""
                                            : dev.state === BluetoothDeviceState.Connecting ? "Connecting…"
                                            : dev.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                                            : dev.connected ? "Disconnect" : "Connect")
                                     : kind === "btd_profile" ? entry.profile.label
                                     : entry.label
                                labelColor: kind === "btd_forget" ? Theme.red : Theme.text
                                sublabel: kind === "btd_connect" ? (dev ? (dev.connected ? "Connected" : "Not connected") + " · " + dev.address : "")
                                        : kind === "btd_output" ? (isOutput ? "Playing through this device" : "Switch the default output here")
                                        : kind === "btd_profile" ? entry.profile.sub
                                        : kind === "btd_trusted" ? "Lets the device reconnect on its own"
                                        : kind === "btd_blocked" ? "Refuse all connections from this device"
                                        : ""
                                onClicked: { root.selectedIndex = btdDelegate.index; root.btActivateDetailItem(entry) }

                                Icon {
                                    visible: (drow.kind === "btd_output" && drow.isOutput) || drow.isProfile
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"
                                    size: 18
                                    color: Theme.accent
                                }

                                Toggle {
                                    visible: drow.kind === "btd_trusted" || drow.kind === "btd_blocked"
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: !drow.dev ? false : drow.kind === "btd_trusted" ? drow.dev.trusted : drow.dev.blocked
                                    onToggled: { root.selectedIndex = btdDelegate.index; root.btActivateDetailItem(drow.entry) }
                                }
                            }
                        }
                    }
                }
            }

            // ── Choose Git repositories ───────────────────────────
            Item {
                anchors.fill: parent
                visible: root.activeSubPage === "git_repos"

                PageHeader {
                    id: gitReposHeader
                    title: "Choose repositories"
                    detail: GitRepos.shown.length + " of " + GitRepos.repos.length + " shown"
                    onBackClicked: keyNav.goBack()
                }

                ListView {
                    id: gitRepoList
                    anchors { left: parent.left; right: parent.right; top: gitReposHeader.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                    model: root.gitRepoItems
                    clip: true

                    delegate: ListRow {
                        id: gitRepoRow
                        required property var modelData
                        required property int index
                        readonly property bool shown: GitRepos.hidden.indexOf(modelData.name) < 0
                        selected: root.selectedIndex === index
                        icon: "git"
                        label: modelData.name
                        labelColor: shown ? Theme.text : Theme.subtext
                        onClicked: { root.selectedIndex = index; keyNav.activateItem() }

                        Toggle {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: gitRepoRow.shown
                            interactive: false
                        }
                    }
                }

                EmptyState {
                    anchors.centerIn: parent
                    visible: GitRepos.repos.length === 0
                    icon: "git"
                    text: "No repositories found in ~/dev"
                }
            }

            }
        }

        // ── Fuzzy search overlay ───────────────────────────────
        Item {
            anchors.fill: parent
            opacity: keyNav.searchOpacity
            visible: keyNav.searchOpacity > 0
            enabled: keyNav.searchActive

            Rectangle { anchors.fill: parent; color: Theme.base }

            // Search field
            Rectangle {
                id: searchBar
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                height: 44
                radius: Theme.radiusMd
                color: Theme.hover

                Icon {
                    id: searchIcon
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    name: "magnify"
                    size: 18
                    color: Theme.subtext
                }

                Row {
                    anchors { left: searchIcon.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.searchQuery
                        font.pixelSize: Theme.textLg - 2
                    }

                    Rectangle {
                        width: 2
                        height: 20
                        color: Theme.accent
                        anchors.verticalCenter: parent.verticalCenter

                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            running: root.searchQuery !== "" || root.immediateSearch || (Theme.vimBinds && root.vimSearchMode)
                            NumberAnimation { to: 0; duration: 500; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
                        }
                    }
                }

                Label {
                    anchors { left: searchIcon.right; leftMargin: 13; verticalCenter: parent.verticalCenter }
                    visible: root.searchQuery === ""
                    text: "Search apps, settings, files, emoji…"
                    color: Theme.subtext
                    font.pixelSize: Theme.textLg - 2
                }

                Label {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    visible: root.searchQuery !== ""
                    text: root.searchResults.length === 0 ? "No results"
                        : root.searchResults.length + (root.searchResults.length === 1 ? " result" : " results")
                    color: Theme.subtext
                    font.pixelSize: Theme.textSm
                }
            }

            ListView {
                id: searchList
                anchors { left: parent.left; right: parent.right; top: searchBar.bottom; bottom: parent.bottom; topMargin: 8; bottomMargin: 8 }
                model: root.searchResults
                clip: true

                delegate: ListRow {
                    id: resultRow
                    required property var modelData
                    required property int index
                    readonly property string kind: modelData.type
                    selected: root.selectedSearchIndex === index
                    label: kind === "math" ? "= " + modelData.label
                         : kind === "web" ? "Search the web for “" + modelData.label + "”"
                         : modelData.label
                    mono: kind === "clipboard" || kind === "file"
                    sublabel: kind === "layout" ? modelData.desc
                            : kind === "menu" ? (modelData.parent ? root.pagePath(modelData.parent) : "Menu")
                            : kind === "page_row" ? (modelData.sub || root.pagePath(modelData.page))
                            : kind === "git_repo" ? "Git · " + modelData.r.branch
                                + (GitRepos.needsAttention(modelData.r) ? " · " + [modelData.r.changed + modelData.r.untracked > 0 ? (modelData.r.changed + modelData.r.untracked) + " changed" : "",
                                    modelData.r.ahead > 0 ? modelData.r.ahead + " to push" : "",
                                    modelData.r.behind > 0 ? modelData.r.behind + " to pull" : ""].filter(x => x).join(", ") : "")
                            : kind === "docker_stack" ? "Docker stack · " + DockerStatus.running(modelData.s) + "/" + modelData.s.containers.length + " running"
                            : kind === "docker_container" ? "Docker container · " + modelData.c.status
                            : kind === "file" ? (modelData.isDir ? "Folder" : "File")
                            : kind === "math" ? modelData.expr + " · Enter to copy"
                            : kind === "web" ? "DuckDuckGo"
                            : kind === "clipboard" ? "Clipboard"
                            : kind === "system_item" ? (modelData.sub || "System setting")
                            : kind === "bar_module" ? "Bar layout"
                            : kind === "emoji" ? "Emoji"
                            : kind === "vpn_country" ? (ProtonVpn.busy === "connect" && ProtonVpn.connectingTo === modelData.code ? "VPN · Connecting…"
                                                        : root.vpnCountry === modelData.code ? "VPN · Connected to " + ProtonVpn.server + " · Enter for servers"
                                                        : "VPN · Connect to the fastest server")
                            : kind === "vpn_server" ? ["VPN server", modelData.s.city,
                                                       !modelData.s.online ? "Maintenance"
                                                       : ProtonVpn.connected && ProtonVpn.server === modelData.s.name ? "Connected"
                                                       : modelData.s.load + "% load"].filter(t => t).join(" · ")
                            : kind === "wifi" ? (modelData.inUse ? "Wi-Fi · Connected" : "Wi-Fi")
                            : kind === "bluetooth" ? (modelData.connected ? "Bluetooth · Connected" : modelData.paired ? "Bluetooth" : "Bluetooth · Available")
                            : kind === "app" ? "Application"
                            : kind === "wallpaper" ? "Wallpaper"
                            : kind === "palette" ? "Color palette"
                            : ""
                    icon: kind === "menu" ? (modelData.icon || "cog")
                        : kind === "page_row" ? modelData.icon
                        : kind === "git_repo" ? "git"
                        : kind === "docker_stack" || kind === "docker_container" ? "docker"
                        : kind === "file" ? (modelData.isDir ? "folder" : "file")
                        : kind === "math" ? "calculator"
                        : kind === "web" ? "web"
                        : kind === "clipboard" ? "clipboard"
                        : kind === "system_item" || kind === "bar_module" ? "cog"
                        : kind === "wifi" ? "wifi"
                        : kind === "vpn_country" ? (root.vpnCountry === modelData.code ? "shieldLock" : "vpn")
                        : kind === "vpn_server" ? (ProtonVpn.connected && ProtonVpn.server === modelData.s.name ? "shieldLock" : "vpn")
                        : kind === "bluetooth" ? Theme.deviceIcon(modelData.dev.icon)
                        : kind === "palette" ? "palette"
                        : ""
                    leading: kind === "app" ? appIconComp
                           : kind === "emoji" ? emojiComp
                           : kind === "wallpaper" ? wallpaperComp
                           : kind === "layout" ? layoutComp
                           : null
                    onClicked: { root.selectedSearchIndex = index; keyNav.activateSearchItem() }

                    Component {
                        id: appIconComp
                        Image {
                            width: 28; height: 28
                            source: root.resolveIcon(resultRow.modelData.icon)
                            sourceSize: Qt.size(56, 56)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                    }
                    Component {
                        id: emojiComp
                        Text {
                            width: 28
                            text: resultRow.modelData.e
                            font.pixelSize: 20
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                    Component {
                        id: wallpaperComp
                        Rectangle {
                            width: 48; height: 30
                            radius: Theme.radiusSm
                            color: Theme.hover
                            clip: true
                            Image {
                                anchors.fill: parent
                                source: "file://" + root.wallpapersDir + resultRow.modelData.file
                                sourceSize: Qt.size(96, 60)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }
                    }
                    Component {
                        id: layoutComp
                        LayoutGlyph { layoutId: resultRow.modelData.id }
                    }

                    Swatches {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: resultRow.kind === "palette"
                        colors: resultRow.kind === "palette" ? resultRow.modelData.swatches : []
                    }

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (resultRow.kind === "layout" && root.currentLayout === resultRow.modelData.id) ||
                                 (resultRow.kind === "palette" && Theme.name === resultRow.modelData.id)
                        name: "check"
                        size: 16
                        color: Theme.accent
                    }

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: resultRow.kind === "menu" || resultRow.kind === "page_row" || (resultRow.kind === "file" && resultRow.modelData.isDir)
                        name: "chevronRight"
                        size: 16
                        color: Theme.subtext
                    }
                }
            }
        }
    }

    // Small schematic of a tiling layout.
    component LayoutGlyph: Rectangle {
        property string layoutId: ""
        width: 34; height: 26
        radius: 4
        color: Theme.hover

        readonly property color tile: Theme.alpha(Theme.text, 0.35)

        Row {
            visible: parent.layoutId === "dwindle"
            anchors.centerIn: parent; spacing: 2
            Rectangle { width: 13; height: 20; radius: 2; color: parent.parent.tile }
            Column {
                spacing: 2
                Rectangle { width: 13; height: 9; radius: 2; color: parent.parent.parent.tile }
                Row {
                    spacing: 2
                    Rectangle { width: 5.5; height: 9; radius: 1.5; color: parent.parent.parent.parent.tile }
                    Rectangle { width: 5.5; height: 9; radius: 1.5; color: parent.parent.parent.parent.tile }
                }
            }
        }
        Row {
            visible: parent.layoutId === "master"
            anchors.centerIn: parent; spacing: 2
            Rectangle { width: 16; height: 20; radius: 2; color: parent.parent.tile }
            Column {
                spacing: 2
                Rectangle { width: 10; height: 9; radius: 2; color: parent.parent.parent.tile }
                Rectangle { width: 10; height: 9; radius: 2; color: parent.parent.parent.tile }
            }
        }
        Row {
            visible: parent.layoutId === "scrolling"
            anchors.centerIn: parent; spacing: 2
            Repeater {
                model: 3
                Rectangle { width: 8; height: 20; radius: 2; color: Theme.alpha(Theme.text, 0.35) }
            }
        }
        Rectangle {
            visible: parent.layoutId === "monocle"
            anchors.centerIn: parent
            width: 28; height: 20; radius: 2; color: parent.tile
        }
    }

    // Row of palette color dots.
    component Swatches: Row {
        property var colors: []
        spacing: 3
        Repeater {
            model: parent.colors
            delegate: Rectangle {
                required property var modelData
                width: 10; height: 10; radius: 5
                color: modelData
            }
        }
    }
}
