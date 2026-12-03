import QtQuick
import Quickshell
import "../"
import "../components"

// Claude subscription usage (state lives in ClaudeUsage). The bar shows the
// 5-hour session limit; the popup every limit with its reset time.
BarText {
    id: root

    icon: "claude"
    iconColor: ClaudeUsage.source !== "" ? Theme.text : Theme.subtext
    text: ClaudeUsage.session ? Math.round(ClaudeUsage.session.pct) + "%" : ""
    color: severity(ClaudeUsage.maxPct)
    moduleId: "claude"
    modulePopup: popup

    function severity(pct) {
        return pct >= 90 ? Theme.red : pct >= 70 ? Theme.yellow : Theme.text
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
