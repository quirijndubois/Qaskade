import QtQuick
import Quickshell
import "../"
import "../components"

// Git status of the repos under ~/dev (state lives in GitRepos). The bar shows
// how many repos have local changes, unpushed or unpulled commits.
BarText {
    id: root

    icon: "git"
    iconColor: GitRepos.attentionCount > 0 ? Theme.text : Theme.subtext
    text: GitRepos.attentionCount > 0 ? String(GitRepos.attentionCount) : ""
    color: GitRepos.behindCount > 0 ? Theme.yellow : Theme.text
    moduleId: "git"
    modulePopup: popup

    Connections {
        target: BarHover
        function onActiveModuleChanged() {
            if (BarHover.activeModule === "git") GitRepos.refresh()
        }
    }

    function ago(d) {
        if (!d) return "never"
        const m = Math.floor((Date.now() - d.getTime()) / 60000)
        return m < 1 ? "just now" : m < 60 ? m + " min ago" : Math.floor(m / 60) + " h ago"
    }

    component IconButton: Item {
        id: btn
        property string icon
        signal clicked()
        width: 26
        height: 26
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusSm
            color: btnMouse.containsMouse ? Theme.hover : "transparent"
        }
        Icon {
            anchors.centerIn: parent
            name: btn.icon
            size: 16
            color: btnMouse.containsMouse ? Theme.text : Theme.subtext
        }
        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    // "↑2" style counter
    component Badge: Row {
        property string icon
        property int count
        property color tint
        visible: count > 0
        spacing: 1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: parent.icon
            size: 13
            color: parent.tint
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: parent.count
            color: parent.tint
            font.pixelSize: Theme.textSm
            font.weight: Font.Medium
        }
    }

    Component {
        id: popup
        Column {
            id: card
            readonly property int popupWidth: 360

            width: parent ? parent.width : 0
            spacing: 10

            PopupHeader {
                title: "Repositories"
                subtitle: GitRepos.fetching ? "Fetching remotes…"
                        : (GitRepos.attentionCount === 0 ? "All clean" : GitRepos.attentionCount + " need attention")
                          + " · fetched " + root.ago(GitRepos.lastFetch)

                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "refresh"
                    opacity: GitRepos.fetching ? 0.4 : 1
                    onClicked: GitRepos.fetch()
                }
            }

            Flickable {
                width: parent.width
                height: Math.min(contentHeight, 380)
                contentHeight: list.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: list
                    width: parent.width

                    Repeater {
                        model: GitRepos.shown

                        Item {
                            id: repoRow
                            required property var modelData
                            readonly property var r: modelData
                            width: list.width
                            height: 40

                            Rectangle {
                                anchors { fill: parent; leftMargin: -6; rightMargin: -6 }
                                radius: Theme.radiusSm
                                color: rowMouse.containsMouse ? Theme.hover : "transparent"
                            }

                            Column {
                                anchors { left: parent.left; right: trailing.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 1

                                Label {
                                    width: parent.width
                                    text: repoRow.r.name
                                    font.pixelSize: Theme.textSm
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                Row {
                                    width: parent.width
                                    spacing: 4
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "branch"
                                        size: 12
                                        color: Theme.subtext
                                    }
                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 16
                                        text: repoRow.r.branch + (repoRow.r.upstream ? "" : " · no upstream")
                                        color: Theme.subtext
                                        font.pixelSize: Theme.textXs
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Row {
                                id: trailing
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: 8

                                Label {
                                    visible: repoRow.r.error !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: repoRow.r.error
                                    color: Theme.red
                                    font.pixelSize: Theme.textXs
                                }
                                Badge {
                                    visible: count > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "pencil"; count: repoRow.r.changed + repoRow.r.untracked; tint: Theme.yellow
                                }
                                Badge {
                                    visible: count > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "arrowUp"; count: repoRow.r.ahead; tint: Theme.accent
                                }
                                Badge {
                                    visible: count > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "arrowDown"; count: repoRow.r.behind; tint: Theme.red
                                }
                                Icon {
                                    visible: !GitRepos.needsAttention(repoRow.r) && repoRow.r.error === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"
                                    size: 14
                                    color: Theme.alpha(Theme.green, 0.7)
                                }
                            }

                            // Click opens a terminal in the repo
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    BarHover.startHide()
                                    GitRepos.openTerminal(repoRow.r)
                                }
                            }
                        }
                    }
                }
            }

            Label {
                visible: GitRepos.shown.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: GitRepos.repos.length === 0 ? "No repositories found in ~/dev"
                    : "No repositories shown. Pick them in Settings → Developer"
                color: Theme.subtext
                font.pixelSize: Theme.textSm
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.hairline
            }

            // Legend
            Row {
                spacing: 14
                Repeater {
                    model: [["pencil", "changes"], ["arrowUp", "to push"], ["arrowDown", "to pull"]]
                    Row {
                        required property var modelData
                        spacing: 3
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: parent.modelData[0]
                            size: 12
                            color: Theme.subtext
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.modelData[1]
                            color: Theme.subtext
                            font.pixelSize: Theme.textXs
                        }
                    }
                }
            }
        }
    }
}
