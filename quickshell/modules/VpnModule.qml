import QtQuick
import Quickshell
import "../"
import "../components"

// Proton VPN (state lives in ProtonVpn). The bar shows a locked shield and the
// server's country while connected, a crossed-out shield otherwise, and pulses
// while connecting or disconnecting. Click to connect to the fastest server or
// disconnect; signed out, it opens the VPN page.
BarText {
    id: root

    readonly property bool busy: ProtonVpn.busy !== ""
    // Country code of the server in use ("NL" for NL#12 and IS-NL#1)
    readonly property string country: ProtonVpn.connected ? ProtonVpn.server.split("#")[0].split("-").pop() : ""

    property color pulseColor: Theme.accent
    SequentialAnimation on pulseColor {
        running: root.busy
        loops: Animation.Infinite
        ColorAnimation { to: Theme.subtext; duration: 600; easing.type: Easing.InOutSine }
        ColorAnimation { to: Theme.accent; duration: 600; easing.type: Easing.InOutSine }
        onStopped: root.pulseColor = Theme.accent
    }

    icon: ProtonVpn.connected ? "shieldLock" : "shieldOff"
    iconColor: busy ? pulseColor : ProtonVpn.connected ? Theme.accent : Theme.subtext
    text: country
    color: Theme.text
    moduleId: "vpn"
    modulePopup: popup

    function toggle() {
        if (!ProtonVpn.signedIn) openSettings()
        else if (ProtonVpn.connected) ProtonVpn.disconnect()
        else ProtonVpn.connect("")
    }

    function openSettings() {
        BarHover.startHide()
        Quickshell.execDetached(["quickshell", "ipc", "-c", "default", "call", "settings", "openVpn"])
    }

    Connections {
        target: BarHover
        function onActiveModuleChanged() {
            if (BarHover.activeModule === "vpn") ProtonVpn.refresh(false)
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
    }

    // Label on the left, value on the right
    component InfoRow: Item {
        property string label
        property string value
        property bool mono: false
        width: parent ? parent.width : 0
        height: 20
        Label {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: parent.label
            color: Theme.subtext
            font.pixelSize: Theme.textSm
        }
        Label {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: Math.min(implicitWidth, parent.width - 90)
            horizontalAlignment: Text.AlignRight
            text: parent.value
            font.family: parent.mono ? Theme.monoFamily : Theme.fontFamily
            font.pixelSize: Theme.textSm
            elide: Text.ElideLeft
        }
    }

    // Clickable row: icon, label, chevron
    component ActionRow: Item {
        id: action
        property string icon
        property string label
        property bool active: true
        signal clicked()
        width: parent ? parent.width : 0
        height: 30
        opacity: active ? 1 : 0.5

        Rectangle {
            anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
            radius: Theme.radiusSm
            color: actionMouse.containsMouse && action.active ? Theme.hover : "transparent"
        }
        Icon {
            id: actionIcon
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            name: action.icon
            size: 16
            color: actionMouse.containsMouse ? Theme.text : Theme.subtext
        }
        Label {
            anchors { left: actionIcon.right; leftMargin: 10; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            text: action.label
            color: actionMouse.containsMouse ? Theme.text : Theme.subtext
            font.pixelSize: Theme.textSm
            elide: Text.ElideRight
        }
        Icon {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            name: "chevronRight"
            size: 14
            color: Theme.subtext
        }
        MouseArea {
            id: actionMouse
            anchors.fill: parent
            enabled: action.active
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.clicked()
        }
    }

    Component {
        id: popup
        Column {
            readonly property int popupWidth: 320
            width: parent ? parent.width : 0
            spacing: 10

            PopupHeader {
                title: "Proton VPN"
                subtitle: !ProtonVpn.installed ? "The protonvpn CLI is not installed"
                        : ProtonVpn.busy === "connect" ? (ProtonVpn.connectingTo ? "Connecting to " + ProtonVpn.connectingTo + "…" : "Connecting…")
                        : ProtonVpn.busy === "disconnect" ? "Disconnecting…"
                        : ProtonVpn.busy === "signout" ? "Signing out…"
                        : !ProtonVpn.loaded ? "Checking…"
                        : !ProtonVpn.signedIn ? "Not signed in"
                        : ProtonVpn.connected ? "Protected · " + ProtonVpn.location
                        : "Not protected"

                Toggle {
                    visible: ProtonVpn.signedIn
                    anchors.verticalCenter: parent.verticalCenter
                    checked: ProtonVpn.connected
                    onToggled: root.toggle()
                }
            }

            Column {
                visible: ProtonVpn.connected
                width: parent.width
                spacing: 4

                InfoRow { label: "Server"; value: ProtonVpn.server; mono: true }
                InfoRow { visible: ProtonVpn.protocol !== ""; label: "Protocol"; value: ProtonVpn.protocol }
                InfoRow { visible: ProtonVpn.load >= 0; label: "Server load"; value: ProtonVpn.load + "%" }
                Meter {
                    visible: ProtonVpn.load >= 0
                    width: parent.width
                    value: ProtonVpn.load
                    fillColor: Theme.accent
                    warnAt: 70
                    critAt: 90
                }
            }

            Label {
                visible: ProtonVpn.error !== ""
                width: parent.width
                text: ProtonVpn.error
                color: Theme.red
                font.pixelSize: Theme.textSm
                wrapMode: Text.Wrap
            }

            Rectangle {
                visible: ProtonVpn.installed
                width: parent.width
                height: 1
                color: Theme.hairline
            }

            Column {
                visible: ProtonVpn.installed
                width: parent.width

                ActionRow {
                    visible: ProtonVpn.signedIn
                    active: !root.busy
                    icon: ProtonVpn.connected ? "shieldOff" : "shieldLock"
                    label: ProtonVpn.connected ? "Disconnect" : "Connect to the fastest server"
                    onClicked: root.toggle()
                }
                ActionRow {
                    icon: ProtonVpn.signedIn ? "web" : "account"
                    label: ProtonVpn.signedIn ? "Choose a country" : "Sign in"
                    onClicked: root.openSettings()
                }
            }
        }
    }
}
