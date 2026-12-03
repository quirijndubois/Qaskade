import Quickshell
import Quickshell.Wayland
import QtQuick
import "../"
import "../components"

// Countdown card in the middle of every screen before the screens go off.
// Click-through and never takes focus; any input cancels it via hypridle.
Variants {
    id: root

    property bool shown: false
    property int remaining: 0
    // 1 → 0 over the countdown
    property real fraction: 0

    readonly property bool urgent: remaining <= 10

    model: Quickshell.screens

    delegate: Component {
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            // No anchors: the compositor centers the surface on the screen
            implicitWidth: card.width + 40
            implicitHeight: card.height + 40
            visible: root.shown || card.opacity > 0
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "qaskade-idle-warning"

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 320
                height: content.implicitHeight + 56
                radius: Theme.radiusLg + 8
                color: Theme.base
                border.width: 1
                border.color: Theme.hairline

                opacity: root.shown ? 1 : 0
                scale: root.shown ? 1 : 0.92
                Behavior on opacity { NumberAnimation { duration: root.shown ? 260 : 180; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }

                property color tint: root.urgent ? Theme.yellow : Theme.text
                Behavior on tint { ColorAnimation { duration: 300 } }

                Column {
                    id: content
                    anchors.centerIn: parent
                    spacing: 18

                    Item {
                        id: dial
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 150
                        height: 150

                        // Smooths the 250 ms steps of the countdown
                        property real level: root.fraction
                        Behavior on level { NumberAnimation { duration: 250 } }
                        onLevelChanged: ring.requestPaint()

                        Canvas {
                            id: ring
                            anchors.fill: parent
                            property color track: Theme.track
                            property color fill: card.tint
                            onTrackChanged: requestPaint()
                            onFillChanged: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d")
                                const r = width / 2 - 6
                                ctx.reset()
                                ctx.lineWidth = 8
                                ctx.lineCap = "round"
                                ctx.strokeStyle = track
                                ctx.beginPath()
                                ctx.arc(width / 2, height / 2, r, 0, 2 * Math.PI)
                                ctx.stroke()
                                if (dial.level <= 0) return
                                ctx.strokeStyle = fill
                                ctx.beginPath()
                                ctx.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * dial.level)
                                ctx.stroke()
                            }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: -4

                            RollingText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: String(root.remaining)
                                color: card.tint
                                font.pixelSize: 56
                                font.weight: Font.DemiBold
                                duration: 380
                                stagger: 50
                            }

                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.remaining === 1 ? "second" : "seconds"
                                color: Theme.subtext
                                font.pixelSize: Theme.textSm
                            }
                        }
                    }

                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 4

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Screen turns off soon"
                            font.pixelSize: Theme.textLg
                            font.weight: Font.DemiBold
                        }

                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Move the mouse or press a key to stay awake"
                            color: Theme.subtext
                            font.pixelSize: Theme.textSm
                        }
                    }
                }
            }
        }
    }
}
