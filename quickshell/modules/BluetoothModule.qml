import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "../"
import "../components"

BarText {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: adapter ? adapter.enabled : false
    readonly property var paired: adapter
        ? adapter.devices.values.filter(d => d.paired || d.connected)
            .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
        : []
    readonly property int connectedCount: paired.filter(d => d.connected).length

    icon: !btEnabled ? "bluetoothOff" : connectedCount > 0 ? "bluetoothConnected" : "bluetooth"
    iconColor: btEnabled ? Theme.text : Theme.subtext

    moduleId: "bluetooth"
    modulePopup: popup

    function openSettings() {
        BarHover.startHide()
        Quickshell.execDetached(["quickshell", "ipc", "-c", "default", "call", "settings", "openBluetooth"])
    }

    function togglePower() {
        // BlueZ won't power a blocked adapter; the script unblocks it first
        if (adapter.state === BluetoothAdapterState.Blocked)
            Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/quickshell/scripts/bt-unblock.sh"])
        else adapter.enabled = !btEnabled
    }

    function toggleDevice(d) {
        if (d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting) return
        if (d.connected) d.disconnect()
        else d.connect()
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openSettings()
    }

    Component {
        id: popup
        Column {
            width: parent ? parent.width : 0
            spacing: 10

            PopupHeader {
                title: "Bluetooth"
                subtitle: !root.adapter ? "No adapter"
                        : root.adapter.state === BluetoothAdapterState.Blocked ? "Blocked by rfkill"
                        : !root.btEnabled ? "Off"
                        : root.connectedCount === 0 ? "No devices connected"
                        : root.connectedCount + (root.connectedCount === 1 ? " device connected" : " devices connected")

                Toggle {
                    visible: !!root.adapter
                    anchors.verticalCenter: parent.verticalCenter
                    checked: root.btEnabled
                    onToggled: root.togglePower()
                }
            }

            // Paired devices, connected first; click to connect or disconnect.
            Column {
                visible: root.btEnabled && root.paired.length > 0
                width: parent.width

                Repeater {
                    model: root.btEnabled ? root.paired.slice(0, 6) : []

                    Item {
                        id: devRow
                        required property var modelData
                        readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting
                                                  || modelData.state === BluetoothDeviceState.Disconnecting
                        readonly property int padBattery: Controllers.battery(modelData)
                        width: parent.width
                        height: 34

                        Rectangle {
                            anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
                            radius: Theme.radiusSm
                            color: devMouse.containsMouse ? Theme.hover : "transparent"
                        }

                        Icon {
                            id: devIcon
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            name: Theme.deviceIcon(devRow.modelData.icon)
                            size: 16
                            color: devRow.modelData.connected ? Theme.accent : Theme.subtext
                        }

                        Label {
                            anchors { left: devIcon.right; leftMargin: 10; right: devStatus.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: devRow.modelData.name
                            color: devRow.modelData.connected ? Theme.text : Theme.subtext
                            font.pixelSize: Theme.textSm
                            elide: Text.ElideRight
                        }

                        Label {
                            id: devStatus
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: devRow.modelData.state === BluetoothDeviceState.Connecting ? "Connecting…"
                                : devRow.modelData.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                                : LibrePods.matches(devRow.modelData) ? LibrePods.summary
                                : devRow.modelData.connected && devRow.modelData.batteryAvailable
                                    ? Math.round(devRow.modelData.battery * 100) + "%"
                                : devRow.padBattery >= 0 ? devRow.padBattery + "%"
                                : devMouse.containsMouse ? (devRow.modelData.connected ? "Disconnect" : "Connect")
                                : ""
                            color: devRow.busy ? Theme.subtext
                                 : LibrePods.matches(devRow.modelData) ? (LibrePods.lowest < 20 ? Theme.red : Theme.subtext)
                                 : devRow.modelData.batteryAvailable && devRow.modelData.battery < 0.2 ? Theme.red
                                 : devRow.padBattery >= 0 && devRow.padBattery < 20 ? Theme.red
                                 : Theme.subtext
                            font.pixelSize: Theme.textSm
                        }

                        MouseArea {
                            id: devMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleDevice(devRow.modelData)
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.hairline
            }

            Item {
                width: parent.width
                height: 22

                Icon {
                    id: settingsIcon
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    name: "bluetoothSettings"
                    size: 16
                    color: settingsMouse.containsMouse ? Theme.text : Theme.subtext
                }

                Label {
                    anchors { left: settingsIcon.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    text: "Bluetooth settings"
                    color: settingsMouse.containsMouse ? Theme.text : Theme.subtext
                    font.pixelSize: Theme.textSm
                }

                Icon {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    name: "chevronRight"
                    size: 14
                    color: Theme.subtext
                }

                MouseArea {
                    id: settingsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openSettings()
                }
            }
        }
    }
}
