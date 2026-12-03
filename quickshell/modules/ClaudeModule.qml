import QtQuick
import QtQuick.Shapes
import Quickshell
import "../"
import "../components"

// Claude subscription usage (state lives in ClaudeUsage). The bar draws a ring
// gauge of the 5-hour session limit around the Claude Code mascot; the popup lists every
// limit with its reset time.
BarText {
    id: root

    moduleId: "claude"
    modulePopup: popup

    // The ring fills clockwise from the top with the session limit and turns
    // yellow at 70% / red at 90%, breathing once it is that close. The
    // mascot takes the colour of whichever limit is fullest (the weekly ones
    // included) and hops whenever session usage goes up.
    trailing: Item {
        id: gauge

        readonly property bool known: ClaudeUsage.source !== ""
        readonly property real pct: ClaudeUsage.session ? Math.max(0, Math.min(100, ClaudeUsage.session.pct)) : 0
        readonly property real d: Theme.barFontSize + 11
        readonly property real stroke: 2
        property real lastPct: -1
        property color ringColor: ClaudeUsage.severity(pct)
        property color glyphColor: !known ? Theme.subtext
                                 : ClaudeUsage.maxPct >= 70 ? ClaudeUsage.severity(ClaudeUsage.maxPct) : Theme.text
        Behavior on ringColor { ColorAnimation { duration: 400 } }
        Behavior on glyphColor { ColorAnimation { duration: 400 } }

        width: d
        height: d

        onPctChanged: {
            if (lastPct >= 0 && pct > lastPct) hop.restart()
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

        // The Claude Code mascot from its startup banner, drawn from the
        // banner's block characters: one pixel per character quadrant, twice
        // as tall as wide like a terminal cell
        Item {
            id: mascot
            readonly property int px: Math.max(1, Math.round(Theme.barFontSize / 13))
            x: Math.round((gauge.d - width) / 2)
            y: Math.round((gauge.d - height) / 2)
            width: 17 * px
            height: 10 * px
            transform: Translate { id: hopShift }

            Repeater {
                // Horizontal runs [x, row, length]
                model: [[2, 0, 13],
                        [2, 1, 2], [5, 1, 7], [13, 1, 2],
                        [0, 2, 17],
                        [2, 3, 13],
                        [2, 4, 1], [4, 4, 1], [12, 4, 1], [14, 4, 1]]
                Rectangle {
                    required property var modelData
                    x: modelData[0] * mascot.px
                    y: modelData[1] * 2 * mascot.px
                    width: modelData[2] * mascot.px
                    height: 2 * mascot.px
                    color: gauge.glyphColor
                }
            }

            SequentialAnimation {
                id: hop
                NumberAnimation { target: hopShift; property: "y"; to: -3; duration: 140; easing.type: Easing.OutQuad }
                NumberAnimation { target: hopShift; property: "y"; to: 0; duration: 320; easing.type: Easing.OutBounce }
            }
        }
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
                        : "Updated " + ClaudeUsage.ago(ClaudeUsage.updated)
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
                            text: (modelData.resets_at ? ClaudeUsage.resetsIn(modelData.resets_at) + " · " : "")
                                  + Math.round(modelData.pct) + "%"
                            color: modelData.pct >= 70 ? ClaudeUsage.severity(modelData.pct) : Theme.subtext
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
