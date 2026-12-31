import QtQuick
import "../"
import "../components"

// Sets the buttons that unlock the lock screen: press them, confirm with
// Options / Menu, press them once more. Reads the controller the way the
// controller guide does (Controllers.buttonDown).
Item {
    id: root

    property bool active: false
    signal backRequested()

    // "idle", "first" (choosing them) or "again" (repeating them)
    property string step: "idle"
    property var first: []
    property var entered: []
    // Something to say about the last attempt, and whether that's bad news
    property string note: ""
    property bool noteBad: false

    readonly property bool isSet: Controllers.comboLength > 0
    readonly property var names: Controllers.names
    readonly property int minimum: 6
    readonly property int maximum: 16

    function _say(text, bad) { note = text; noteBad = bad === true; if (noteBad) shake.restart() }
    function begin() { step = "first"; first = []; entered = []; _say("") }
    function cancel() { step = "idle"; first = []; entered = [] }
    function remove() { if (isSet) { Controllers.setCombo([]); _say("Combination removed") } }

    // Esc on the keyboard; false when there's nothing to cancel
    function stepBack() {
        if (step === "idle") return false
        cancel()
        return true
    }

    onActiveChanged: { cancel(); _say("") }

    function _button(name) {
        if (step === "idle") {
            if (name === "south") begin()
            else if (name === "north") remove()
            else if (name === "east") backRequested()
            return
        }
        if (name === "ps") { cancel(); return }
        if (step === "first" && name === "start") {
            if (entered.length < minimum) { _say("Use at least " + minimum + " buttons", true); return }
            first = entered
            entered = []
            step = "again"
            _say("")
            return
        }
        if (!Controllers.comboButtons.includes(name)) return
        if (step === "first" && entered.length >= maximum) { _say(maximum + " is the most", true); return }
        entered = entered.concat([name])
        if (step === "first") { _say(""); return }
        if (entered.length < first.length) return
        if (entered.join() === first.join()) {
            Controllers.setCombo(entered)
            cancel()
            _say("Saved. Try it on the lock screen")
        } else {
            begin()
            _say("That wasn't the same. Start again", true)
        }
    }

    Connections {
        target: Controllers
        enabled: root.active
        function onButtonDown(name) { root._button(name) }
    }

    component Action: Rectangle {
        id: action
        property string key
        property string text
        property bool primary: false
        signal triggered()
        width: actionRow.implicitWidth + 28
        height: 38
        radius: Theme.radiusMd
        color: primary ? Theme.accent : actionHover.hovered ? Theme.track : Theme.hover
        Behavior on color { ColorAnimation { duration: 100 } }
        Row {
            id: actionRow
            anchors.centerIn: parent
            spacing: 8
            Label { text: root.names[action.key]; color: action.primary ? Theme.base : Theme.subtext; font.weight: Font.DemiBold }
            Label { text: action.text; color: action.primary ? Theme.base : Theme.text; font.weight: Font.Medium }
        }
        HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: action.triggered() }
    }

    Column {
        anchors { left: parent.left; right: parent.right; leftMargin: 32; rightMargin: 32; verticalCenter: parent.verticalCenter; verticalCenterOffset: -8 }
        spacing: 18

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 60
            height: 60
            radius: 30
            color: root.isSet || root.step !== "idle" ? Theme.alpha(Theme.accent, 0.2) : Theme.hover
            Behavior on color { ColorAnimation { duration: 140 } }
            Icon {
                anchors.centerIn: parent
                name: "gamepad"
                size: 28
                color: root.isSet || root.step !== "idle" ? Theme.accent : Theme.subtext
            }
        }

        Column {
            width: parent.width
            spacing: 6
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.step === "first" ? "Press your combination"
                    : root.step === "again" ? "Now press it once more"
                    : root.isSet ? "Your controller unlocks the screen" : "Unlock with your controller"
                font.pixelSize: Theme.textLg
                font.weight: Font.DemiBold
            }
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.step === "first" ? root.minimum + " to " + root.maximum + " buttons, one after the other. The sticks only count pressed in."
                    : root.step === "again" ? "To be sure it's the one you meant."
                    : root.isSet ? "Press your " + Controllers.comboLength + " buttons on the lock screen. After 5 wrong tries it asks for your password."
                    : "Choose a series of buttons to press on the lock screen instead of typing your password."
                color: Theme.subtext
                font.pixelSize: Theme.textSm
            }
        }

        // What's been pressed: the buttons themselves, dots when repeating
        Flow {
            id: pressedRow
            visible: root.step !== "idle"
            readonly property int count: root.step === "again" ? root.first.length : Math.max(root.minimum, root.entered.length)
            width: Math.min(parent.width, Math.min(count, 8) * 48 - 8)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            transform: Translate { id: shift }
            Repeater {
                model: pressedRow.count
                Rectangle {
                    id: slot
                    required property int index
                    readonly property bool filled: index < root.entered.length
                    width: 40
                    height: 40
                    radius: Theme.radiusMd
                    color: filled ? Theme.accent : Theme.hover
                    scale: filled ? 1 : 0.9
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }
                    Label {
                        anchors.centerIn: parent
                        text: !slot.filled ? "" : root.step === "again" ? "•" : root.names[root.entered[slot.index]] ?? ""
                        color: Theme.base
                        font.weight: Font.DemiBold
                        font.pixelSize: text.length > 2 ? Theme.textXs : Theme.textMd
                    }
                }
            }
        }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: shift; property: "x"; to: 9; duration: 45 }
            NumberAnimation { target: shift; property: "x"; to: -7; duration: 70 }
            NumberAnimation { target: shift; property: "x"; to: 4; duration: 60 }
            NumberAnimation { target: shift; property: "x"; to: 0; duration: 50 }
        }

        Label {
            width: parent.width
            height: 18
            horizontalAlignment: Text.AlignHCenter
            text: root.note
            color: root.noteBad ? Theme.red : Theme.green
            font.pixelSize: Theme.textSm
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Action {
                visible: root.step === "idle"
                key: "south"; primary: true
                text: root.isSet ? "Change" : "Choose buttons"
                onTriggered: root.begin()
            }
            Action {
                visible: root.step === "idle" && root.isSet
                key: "north"
                text: "Remove"
                onTriggered: root.remove()
            }
            Action {
                visible: root.step === "first"
                key: "start"; primary: root.entered.length >= root.minimum
                text: "Done"
                onTriggered: root._button("start")
            }
            Action {
                visible: root.step !== "idle"
                key: "ps"
                text: "Cancel"
                onTriggered: root.cancel()
            }
        }
    }
}
