pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Proton VPN through the protonvpn CLI (account and connection from
// scripts/protonvpn-status.py), for the VPN bar module and Settings →
// Connections → VPN. Whether the tunnel is up is watched cheaply through the
// proton0 interface; the CLI is only asked again when that changes, after an
// action, or while the page is open.
Singleton {
    id: root

    readonly property bool enabled: Theme.showVpn !== "disabled"
    // Set by Settings → Connections, which polls even with the module off
    property bool pageOpen: false

    property bool installed: true
    property bool loaded: false
    property string account: ""
    readonly property bool signedIn: account !== ""
    property bool connected: false
    property string server: ""
    property string location: ""
    property int load: -1
    property string protocol: ""
    // [{ name, code }], fetched once per page visit while signed in
    property var countries: []
    // Servers of one country, from loadServers(): [{ name, city, load, score,
    // features, tier, online, entry }], best score first
    property string serversCountry: ""
    property var servers: []
    property bool serversLoading: false

    // "connect" | "disconnect" | "signout" while that command runs
    property string busy: ""
    // Country code, server name, or "" for the fastest server, being connected to
    property string connectingTo: ""
    property string error: ""

    // Sign-in runs `protonvpn signin` and answers its prompts over stdin.
    // signinStage: "" (idle) | "working" | "code" | "pin" | "touch" | "insert"
    property string signinStage: ""
    property string signinError: ""
    readonly property bool signingIn: signinStage !== ""
    signal signinFinished(bool ok)
    property string _signinUser: ""
    property string _signinPassword: ""
    property bool _signinTotp: false
    property bool _signinRestart: false
    property string _signinBuf: ""
    property string _signinLog: ""

    // Countries are also fetched whenever the page is open without them, and a
    // run that is fetching them isn't restarted without. Signed out, the
    // script just returns none.
    function refresh(withCountries) {
        statusProc.withCountries = !!withCountries || (pageOpen && countries.length === 0)
                                   || (statusProc.running && statusProc.withCountries)
        statusProc.running = false
        statusProc.running = true
    }

    // code: two-letter country code, or "" for the fastest server
    function connect(code) {
        connectingTo = code || ""
        _run("connect", code ? ["protonvpn", "connect", "--country", code] : ["protonvpn", "connect"])
    }
    // name: a server like "NL#12"
    function connectServer(name) {
        connectingTo = name
        _run("connect", ["protonvpn", "connect", name])
    }
    function disconnect() { _run("disconnect", ["protonvpn", "disconnect"]) }

    function loadServers(code) {
        if (code !== serversCountry) servers = []
        serversCountry = code
        serversLoading = true
        serversProc.running = false
        serversProc.running = true
    }
    function signOut() { _run("signout", ["protonvpn", "signout"]) }

    function _run(kind, cmd) {
        if (busy !== "") return
        busy = kind
        error = ""
        actionProc.command = cmd
        actionProc.running = true
    }

    function signIn(username, password) {
        if (signinProc.running || username === "") return
        _signinUser = username
        _signinPassword = password
        _signinTotp = false
        _startSignin()
    }

    // Asks for an authenticator code instead of waiting for a security key
    function useTotp() {
        if (!signingIn || _signinTotp) return
        _signinTotp = true
        _signinRestart = true
        signinProc.running = false
    }

    // Answers the prompt shown for signinStage (a code, a PIN, or "" to retry the key)
    function submitSignin(text) {
        if (!signinProc.running) return
        signinError = ""
        signinStage = "working"
        signinProc.write(text + "\n")
    }

    function cancelSignin() {
        _signinPassword = ""
        signinStage = ""
        signinError = ""
        signinProc.running = false
    }

    function _startSignin() {
        signinError = ""
        signinStage = "working"
        _signinBuf = ""
        _signinLog = ""
        // setsid drops the controlling terminal (when quickshell has one), so
        // getpass falls back to reading the password from stdin.
        signinProc.command = ["setsid", "-w", "protonvpn", "signin", _signinUser].concat(_signinTotp ? ["--totp"] : [])
        signinProc.running = true
    }

    // Prompts the CLI prints, in the order they can appear. They don't end in
    // a newline and can arrive split across reads, so output is buffered.
    readonly property var _signinPrompts: [
        { re: /Password:/, stage: "password" },
        { re: /2FA Token:?/, stage: "code" },
        { re: /Invalid two-factor authentication code\. Please try again\./, error: "Wrong code, try again" },
        { re: /Waiting for security key|Press the button on your security key/, stage: "touch" },
        { re: /Security key PIN:?/, stage: "pin" },
        { re: /No security key detected[^\n]*Enter:?/, stage: "insert" },
        { re: /Security key read/, stage: "working" },
    ]

    function _onSigninOutput(data) {
        _signinLog += data
        _signinBuf += data
        for (;;) {
            let first = null, at = -1, len = 0
            for (const p of _signinPrompts) {
                const m = p.re.exec(_signinBuf)
                if (m && (at < 0 || m.index < at)) { first = p; at = m.index; len = m[0].length }
            }
            if (!first) break
            _signinBuf = _signinBuf.slice(at + len)
            if (first.stage === "password") {
                signinProc.write(_signinPassword + "\n")
            } else if (first.error) {
                signinError = first.error
            } else {
                signinStage = first.stage
            }
        }
        if (_signinBuf.length > 400) _signinBuf = _signinBuf.slice(-200)
    }

    // The last "Error: …" line the CLI printed, without the prefix
    function _lastError(text) {
        const lines = text.split("\n").filter(l => l.startsWith("Error:"))
        return lines.length > 0 ? lines[lines.length - 1].slice(6).trim() : ""
    }

    onEnabledChanged: if (enabled) refresh(false)
    onPageOpenChanged: if (pageOpen) refresh(true)
    Component.onCompleted: refresh(false)

    Process {
        id: statusProc
        property bool withCountries: false
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/protonvpn-status.py"]
                 .concat(withCountries ? ["--countries"] : [])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    root.installed = d.installed
                    if (d.installed) {
                        root.account = d.account
                        root.connected = d.connected
                        root.server = d.server
                        root.location = d.location
                        root.load = d.load
                        root.protocol = d.protocol
                        if (d.countries) root.countries = d.countries
                        if (!d.account) root.countries = []
                        // Once per session, so search can find countries
                        else if (!d.countries && root.countries.length === 0) Qt.callLater(() => root.refresh(true))
                    }
                    root.loaded = true
                } catch (e) {}
            }
        }
    }

    Process {
        id: serversProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/protonvpn-status.py",
                  "--servers", root.serversCountry]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text)
                    if (d.country === root.serversCountry) root.servers = d.servers
                } catch (e) {}
                root.serversLoading = false
            }
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: (exitCode) => {
            if (exitCode !== 0)
                root.error = root._lastError(actionErr.text + "\n" + actionOut.text)
                             || (root.busy === "connect" ? "Connection failed" : "protonvpn " + root.busy + " failed")
            root.busy = ""
            root.connectingTo = ""
            root.refresh(false)
        }
    }

    Process {
        id: signinProc
        stdinEnabled: true
        environment: ({ PYTHONUNBUFFERED: "1" })
        stdout: SplitParser { splitMarker: ""; onRead: data => root._onSigninOutput(data) }
        stderr: SplitParser { splitMarker: ""; onRead: data => root._onSigninOutput(data) }
        onExited: (exitCode) => {
            // Restarted by useTotp(), or killed by cancelSignin()
            if (root._signinRestart) { root._signinRestart = false; root._startSignin(); return }
            if (root.signinStage === "") return
            const ok = exitCode === 0
            root.signinError = ok ? "" : root._lastError(root._signinLog) || "Sign-in failed"
            root._signinPassword = ""
            root.signinStage = ""
            if (ok) root.refresh(true)
            root.signinFinished(ok)
        }
    }

    // proton0 only exists while the tunnel is up
    Process {
        id: linkProc
        command: ["test", "-e", "/sys/class/net/proton0"]
        onExited: (exitCode) => {
            const up = exitCode === 0
            if (up !== root.connected && root.busy === "" && !statusProc.running) root.refresh(false)
        }
    }

    Timer {
        interval: root.pageOpen || BarHover.activeModule === "vpn" ? 2000 : 5000
        running: root.installed && (root.enabled || root.pageOpen)
        repeat: true
        onTriggered: if (!linkProc.running) linkProc.running = true
    }
}
