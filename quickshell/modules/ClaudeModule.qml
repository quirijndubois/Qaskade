import QtQuick
import QtQuick.Shapes
import Quickshell
import "../"
import "../components"

// Claude subscription usage (state lives in ClaudeUsage). The bar draws a ring
// gauge of the 5-hour session limit around the Claude logo; the popup lists every
// limit with its reset time.
BarText {
    id: root

    moduleId: "claude"
    modulePopup: popup

    function severity(pct) {
        return pct >= 90 ? Theme.red : pct >= 70 ? Theme.yellow : Theme.text
    }

    // The ring fills clockwise from the top with the session limit and turns
    // yellow at 70% / red at 90%, breathing once it is that close. The
    // logo takes the colour of whichever limit is fullest (the weekly ones
    // included) and spins once whenever session usage goes up.
    trailing: Item {
        id: gauge

        readonly property bool known: ClaudeUsage.source !== ""
        readonly property real pct: ClaudeUsage.session ? Math.max(0, Math.min(100, ClaudeUsage.session.pct)) : 0
        readonly property real d: Theme.barFontSize + 9
        readonly property real stroke: 2
        property real lastPct: -1
        property color ringColor: root.severity(pct)
        property color glyphColor: !known ? Theme.subtext
                                 : ClaudeUsage.maxPct >= 70 ? root.severity(ClaudeUsage.maxPct) : Theme.text
        Behavior on ringColor { ColorAnimation { duration: 400 } }
        Behavior on glyphColor { ColorAnimation { duration: 400 } }

        width: d
        height: d

        onPctChanged: {
            if (lastPct >= 0 && pct > lastPct) spin.restart()
            lastPct = pct
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            // Track
            ShapePath {
                fillColor: "transparent"
                strokeColor: Theme.track
                strokeWidth: gauge.stroke
                PathAngleArc {
                    centerX: gauge.d / 2; centerY: gauge.d / 2
                    radiusX: (gauge.d - gauge.stroke) / 2; radiusY: radiusX
                    startAngle: 0; sweepAngle: 360
                    moveToStart: true
                }
            }
        }

        Shape {
            id: fill
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            visible: gauge.known && sweep > 0.5
            property real sweep: gauge.pct * 3.6
            Behavior on sweep { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }

            ShapePath {
                fillColor: "transparent"
                strokeColor: gauge.ringColor
                strokeWidth: gauge.stroke
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: gauge.d / 2; centerY: gauge.d / 2
                    radiusX: (gauge.d - gauge.stroke) / 2; radiusY: radiusX
                    startAngle: -90; sweepAngle: fill.sweep
                    moveToStart: true
                }
            }

            SequentialAnimation on opacity {
                running: gauge.known && gauge.pct >= 90
                loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                onStopped: fill.opacity = 1
            }
        }

        // The Claude logo (path in a 4.233 unit viewBox)
        Item {
            id: sparkle
            anchors.centerIn: parent
            width: Theme.barFontSize - 1
            height: width

            Shape {
                width: 4.233
                height: 4.233
                scale: sparkle.width / 4.233
                transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: gauge.glyphColor
                    strokeColor: "transparent"
                    PathSvg { path: "m1 2.73.726-.408.012-.036-.012-.02h-.035l-.122-.007-.415-.011-.36-.015-.35-.019-.087-.018-.082-.109.008-.054.074-.05.106.01.233.016.351.024.255.015.376.04h.06l.009-.025-.02-.015-.017-.015-.363-.246-.392-.26-.206-.15-.111-.075L.58 1.23l-.024-.155.101-.111.136.01.034.009.138.105.293.228.384.282.056.047.022-.016.003-.011-.025-.042-.209-.377-.222-.384-.1-.159-.025-.095a.5.5 0 0 1-.016-.112l.115-.157.063-.02.154.02.064.057.096.217.154.344.24.466.07.139.037.128.014.04h.024V1.66l.02-.263.036-.323L2.25.66l.012-.117.058-.14.115-.076.09.043.074.106-.01.068-.045.285-.086.447-.056.3h.033l.037-.038.152-.2.254-.319.113-.126.13-.14.085-.066h.159l.117.174-.053.18-.164.207-.135.176-.195.262-.121.21.011.016.029-.002.44-.094.237-.043.283-.049.129.06.014.061-.05.124-.304.075-.355.071-.53.126-.006.004.007.01.239.022.102.006h.25l.464.034.122.08.073.099-.012.075-.187.095-.253-.06-.59-.14-.201-.05h-.028v.016l.168.165.309.279.386.359.02.089-.05.07-.052-.008-.34-.255-.13-.115-.297-.25h-.02v.026l.068.1.361.543.02.166-.027.055-.094.032-.102-.018-.212-.297-.218-.334-.175-.299-.022.012-.104 1.118-.048.057-.113.043-.093-.071-.05-.115.05-.228.06-.296.048-.236.044-.292.026-.098-.001-.006-.022.003-.22.303-.336.453-.266.284-.064.026-.11-.057.01-.102.062-.091.368-.468.221-.29.143-.167v-.024h-.009l-.976.634-.174.022-.075-.07.01-.115.035-.037z" }
                }
            }

            RotationAnimation on rotation {
                id: spin
                running: false
                from: 0; to: 360
                duration: 800
                easing.type: Easing.OutCubic
            }
        }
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

    Connections {
        target: BarHover
        function onActiveModuleChanged() {
            if (BarHover.activeModule === "claude") ClaudeUsage.refresh(false)
        }
    }

    Component {
        id: popup
        Column {
            width: parent ? parent.width : 0
            spacing: 12

            PopupHeader {
                title: "Claude" + (ClaudeUsage.plan ? " " + ClaudeUsage.plan.charAt(0).toUpperCase() + ClaudeUsage.plan.slice(1) : "")
                subtitle: ClaudeUsage.source === "" ? "No usage data yet"
                        : "Updated " + root.ago(ClaudeUsage.updated)
                          + (ClaudeUsage.source === "statusline" ? " from Claude Code" : "")

                Item {
                    id: refreshBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusSm
                        color: refreshMouse.containsMouse ? Theme.hover : "transparent"
                    }
                    Icon {
                        anchors.centerIn: parent
                        name: "refresh"
                        size: 16
                        color: refreshMouse.containsMouse ? Theme.text : Theme.subtext
                    }
                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ClaudeUsage.refresh(true)
                    }
                }
            }

            Repeater {
                model: ClaudeUsage.limits

                Column {
                    required property var modelData
                    width: parent.width
                    spacing: 6

                    Item {
                        width: parent.width
                        implicitHeight: limitLabel.implicitHeight

                        Label {
                            id: limitLabel
                            anchors.left: parent.left
                            text: modelData.label
                            font.pixelSize: Theme.textSm
                            font.weight: Font.Medium
                        }
                        Label {
                            anchors { right: parent.right; baseline: limitLabel.baseline }
                            text: (modelData.resets_at ? root.resetsIn(modelData.resets_at) + " · " : "")
                                  + Math.round(modelData.pct) + "%"
                            color: modelData.pct >= 70 ? root.severity(modelData.pct) : Theme.subtext
                            font.pixelSize: Theme.textSm
                        }
                    }

                    Meter {
                        width: parent.width
                        value: modelData.pct
                        warnAt: 70
                        critAt: 90
                    }
                }
            }
        }
    }
}
