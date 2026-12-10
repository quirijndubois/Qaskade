import QtQuick
import Quickshell
import "../"
import "../components"

// Docker compose stacks and their containers (state lives in DockerStatus).
// The bar shows the whale, with a "!" when a stack is partly down (yellow) or
// a container is unhealthy (red).
BarText {
    id: root

    readonly property bool unhealthy: DockerStatus.stacks.some(st => DockerStatus.unhealthy(st) > 0)
    readonly property bool problem: DockerStatus.available && (unhealthy || DockerStatus.degradedStacks > 0)

    icon: "docker"
    iconColor: !DockerStatus.available ? Theme.subtext
             : DockerStatus.runningContainers > 0 ? Theme.text : Theme.subtext
    text: problem ? "!" : ""
    color: unhealthy ? Theme.red : Theme.yellow
    moduleId: "docker"
    modulePopup: popup

    Connections {
        target: BarHover
        function onActiveModuleChanged() {
            if (BarHover.activeModule === "docker") DockerStatus.refresh()
        }
    }

    function stateColor(running, total, unhealthy) {
        return running === 0 ? Theme.subtext
             : running < total || unhealthy > 0 ? Theme.yellow
             : Theme.green
    }

    // Start / stop button shown on hover (or while the action runs)
    component ActionButton: Item {
        id: btn
        property bool isRunning
        property bool busy
        property bool rowHovered
        readonly property bool hovered: btnMouse.containsMouse
        signal clicked()
        width: 24
        height: 24
        visible: rowHovered || busy
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusSm
            color: btnMouse.containsMouse ? Theme.selected : "transparent"
        }
        Icon {
            anchors.centerIn: parent
            name: btn.busy ? "refresh" : btn.isRunning ? "stop" : "play"
            size: 14
            color: btn.busy ? Theme.subtext : btnMouse.containsMouse ? Theme.text : Theme.subtext
            RotationAnimation on rotation {
                running: btn.busy
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                onStopped: parent.rotation = 0
            }
        }
        MouseArea {
            id: btnMouse
            anchors.fill: parent
            enabled: !btn.busy
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component ContainerRow: Item {
        id: cRow
        property var c
        property bool indented: false
        readonly property bool isRunning: c.state === "running"
        width: parent ? parent.width : 0
        height: 26

        Rectangle {
            anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
            radius: Theme.radiusSm
            color: cMouse.containsMouse ? Theme.hover : "transparent"
        }
        Rectangle {
            id: cDot
            x: cRow.indented ? 16 : 2
            anchors.verticalCenter: parent.verticalCenter
            width: 6; height: 6; radius: 3
            color: cRow.c.health === "unhealthy" ? Theme.red
                 : cRow.isRunning ? (cRow.c.health === "starting" ? Theme.yellow : Theme.green)
                 : Theme.subtext
        }
        Label {
            anchors { left: cDot.right; leftMargin: 8; right: cUsage.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            text: cRow.c.service || cRow.c.name
            color: cRow.isRunning ? Theme.text : Theme.subtext
            font.pixelSize: Theme.textSm
            elide: Text.ElideRight
        }
        Label {
            id: cUsage
            anchors { right: cStatus.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: cRow.isRunning ? DockerStatus.usageText([cRow.c]) : ""
            color: Theme.subtext
            font.pixelSize: Theme.textXs
        }
        Label {
            id: cStatus
            anchors { right: cBtn.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
            text: cRow.c.health === "unhealthy" ? "unhealthy" : cRow.c.status
            color: cRow.c.health === "unhealthy" ? Theme.red : Theme.subtext
            font.pixelSize: Theme.textXs
        }
        MouseArea {
            id: cMouse
            anchors.fill: parent
            hoverEnabled: true
        }
        ActionButton {
            id: cBtn
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            isRunning: cRow.isRunning
            busy: DockerStatus.isPending(cRow.c.id)
            rowHovered: cMouse.containsMouse || cBtn.hovered
            onClicked: DockerStatus.containerAction(cRow.c.id, cRow.isRunning ? "stop" : "start")
        }
    }

    Component {
        id: popup
        Column {
            id: card
            readonly property int popupWidth: 360
            // Stack whose containers are expanded
            property string expanded: ""

            width: parent ? parent.width : 0
            spacing: 10

            PopupHeader {
                title: "Docker"
                subtitle: !DockerStatus.available ? "Docker daemon not reachable"
                        : DockerStatus.runningStacks + " of " + DockerStatus.composeStacks.length + " stacks up · "
                          + DockerStatus.runningContainers + " containers running"
            }

            Flickable {
                visible: DockerStatus.available
                width: parent.width
                height: Math.min(contentHeight, 400)
                contentHeight: list.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: list
                    width: parent.width

                    Repeater {
                        model: DockerStatus.composeStacks

                        Column {
                            id: stack
                            required property var modelData
                            readonly property var s: modelData
                            readonly property int running: DockerStatus.running(s)
                            readonly property int total: s.containers.length
                            readonly property bool open: card.expanded === s.name
                            width: list.width

                            Item {
                                width: parent.width
                                height: 32

                                Rectangle {
                                    anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
                                    radius: Theme.radiusSm
                                    color: stackMouse.containsMouse ? Theme.hover : "transparent"
                                }
                                Rectangle {
                                    id: dot
                                    x: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 8; height: 8; radius: 4
                                    color: root.stateColor(stack.running, stack.total, DockerStatus.unhealthy(stack.s))
                                }
                                Label {
                                    anchors { left: dot.right; leftMargin: 10; right: usage.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: stack.s.name
                                    color: stack.running > 0 ? Theme.text : Theme.subtext
                                    font.pixelSize: Theme.textSm
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                Label {
                                    id: usage
                                    anchors { right: count.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                    text: DockerStatus.usageText(stack.s.containers)
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textXs
                                }
                                Label {
                                    id: count
                                    anchors { right: stackBtn.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                    text: stack.running + "/" + stack.total
                                    color: Theme.subtext
                                    font.pixelSize: Theme.textSm
                                }
                                Icon {
                                    id: chevron
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    name: "chevronRight"
                                    size: 14
                                    color: Theme.subtext
                                    rotation: stack.open ? 90 : 0
                                    Behavior on rotation { NumberAnimation { duration: 150 } }
                                }
                                MouseArea {
                                    id: stackMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: card.expanded = stack.open ? "" : stack.s.name
                                }
                                ActionButton {
                                    id: stackBtn
                                    anchors { right: chevron.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                    isRunning: stack.running > 0
                                    busy: DockerStatus.isPending(stack.s.name)
                                    rowHovered: stackMouse.containsMouse || stackBtn.hovered
                                    onClicked: DockerStatus.stackAction(stack.s.name, stack.running > 0 ? "stop" : "start")
                                }
                            }

                            Repeater {
                                model: stack.open ? stack.s.containers : []
                                ContainerRow {
                                    required property var modelData
                                    width: stack.width
                                    c: modelData
                                    indented: true
                                }
                            }
                        }
                    }

                    SectionLabel {
                        visible: DockerStatus.looseContainers.length > 0
                        text: "Other containers"
                        topPadding: 8
                        bottomPadding: 4
                    }

                    Repeater {
                        model: DockerStatus.looseContainers
                        ContainerRow {
                            required property var modelData
                            width: list.width
                            c: modelData
                        }
                    }
                }
            }

            Label {
                visible: DockerStatus.available && DockerStatus.stacks.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "No containers"
                color: Theme.subtext
                font.pixelSize: Theme.textSm
            }
        }
    }
}
