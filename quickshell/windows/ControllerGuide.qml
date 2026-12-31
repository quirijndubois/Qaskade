import QtQuick
import QtQuick.Shapes
import "../"
import "../components"

// What every controller button does, on a drawing of a controller that follows
// the one in your hands. Pressing something explains it instead of doing it;
// only back and the shoulder buttons (switching tabs) work, and not while
// PS / Xbox is held, so its combinations can be tried out safely.
Item {
    id: root

    property bool active: false
    signal backRequested()

    // 0 with PS / Xbox held, 1 in the menu, 2 on the on-screen keyboard
    property int mode: 0
    property string selected: "ps"

    readonly property var held: active ? Controllers.held : []
    readonly property bool psHeld: held.includes("ps")

    readonly property var names: Controllers.names

    // [label, what it does]
    readonly property var modes: [
        { title: "Hold " + names.ps, keys: {
            ps: ["Open menu", "A short press on its own. The same closes the menu again."],
            dpad: ["Focus window", "Go to the window in that direction."],
            leftStick: ["Move window", "Move the window you're in, in that direction."],
            l1: ["← Workspace", "Go to the previous workspace."],
            r1: ["Workspace →", "Go to the next workspace. Past the last one is a fresh, empty one."],
            l2: ["← Take window", "Go to the previous workspace and take this window along."],
            r2: ["Take window →", "Go to the next workspace and take this window along."],
            south: ["App launcher", "Open the list of apps."],
            east: ["Close window", "Keep holding it for a moment, so a slip doesn't close your game."],
            north: ["Fullscreen", "Make the window fullscreen, or normal again."],
            west: ["Keyboard", "Open or close the on-screen keyboard. It types in every app."],
            l3: ["Float", "Press the left stick in to let the window float, or tile it again."],
            r3: ["Keyboard", "Press the right stick in: the on-screen keyboard too."] } },
        { title: "In the menu", keys: {
            ps: ["Close menu", "A short press."],
            dpad: ["Move", "Move through the list. Keep holding to go on."],
            leftStick: ["Move", "The same as the d-pad."],
            l1: ["Jump up", "Several rows at once. In the wallpaper picker: the previous category."],
            r1: ["Jump down", "Several rows at once. In the wallpaper picker: the next category."],
            l2: ["Volume down", "Works on every page."],
            r2: ["Volume up", "Works on every page."],
            south: ["Select", "Open or switch what's selected."],
            east: ["Back", "One page back; closes the menu from the first page."],
            north: ["Refresh", "Search again for networks and devices, or pick a random wallpaper."],
            west: ["Refresh", "Search again for networks and devices, or pick a random wallpaper."],
            start: ["App launcher", "Straight to the list of apps."] } },
        { title: "On the keyboard", keys: {
            ps: ["Open menu", "A short press. You can type in the menu's search too."],
            dpad: ["Pick a key", "Move over the keys. Keep holding to go on."],
            leftStick: ["Pick a key", "The same as the d-pad."],
            l1: ["Cursor left", "Move the text cursor back."],
            r1: ["Cursor right", "Move the text cursor ahead."],
            l2: ["Shift", "Once for one capital, twice for caps lock, again for off."],
            r2: ["Enter", "Go to a new line, or send."],
            south: ["Type", "Type the key. Keep holding to repeat it."],
            east: ["Close", "Close the keyboard."],
            north: ["Space", "Type a space from anywhere."],
            west: ["Delete", "Delete a character. Keep holding for more."],
            l3: ["123 / Fn", "Press the left stick in: letters, numbers, function keys."],
            rightStick: ["Move keyboard", "Push the keyboard anywhere on the screen."],
            start: ["Enter", "The same as " + names.r2 + "."] } }
    ]
    readonly property var keys: modes[mode].keys
    readonly property var info: keys[selected] ?? null

    readonly property var leftSide: ["l2", "l1", "dpad", "leftStick", "l3", "ps"].filter(k => keys[k])
    readonly property var rightSide: ["r2", "r1", "north", "east", "south", "west", "r3", "rightStick", "start"].filter(k => keys[k])

    function setMode(m) {
        mode = (m + modes.length) % modes.length
        if (!keys[selected]) selected = "south"
    }

    // The label a button belongs to
    function _key(name) { return ["up", "down", "left", "right"].includes(name) ? "dpad" : name }

    // With the keyboard: 1 / -1 through the labels
    function move(step) {
        const all = leftSide.concat(rightSide)
        selected = all[(all.indexOf(selected) + step + all.length) % all.length]
    }

    onActiveChanged: if (active) { mode = 0; selected = "ps" }

    Connections {
        target: Controllers
        enabled: root.active
        function onButtonDown(name) {
            if (name === "ps") root.setMode(0)
            else if (!root.psHeld) {
                if (name === "east") { root.backRequested(); return }
                if (name === "l1") root.setMode(root.mode - 1)
                if (name === "r1") root.setMode(root.mode + 1)
            }
            const k = root._key(name)
            if (root.keys[k]) root.selected = k
        }
    }

    // A button's name in a rounded box
    component Cap: Rectangle {
        property string key
        property bool on: false
        width: Math.max(26, capLabel.implicitWidth + 12)
        height: 24
        radius: Theme.radiusSm
        color: on ? Theme.accent : Theme.track
        Behavior on color { ColorAnimation { duration: 140 } }
        Label {
            id: capLabel
            anchors.centerIn: parent
            text: root.names[parent.key] ?? ""
            color: parent.on ? Theme.base : Theme.text
            font.pixelSize: text.length > 2 ? Theme.textXs : Theme.textSm
            font.weight: Font.DemiBold
        }
    }

    // ── Tabs ──────────────────────────────────────────────────
    Rectangle {
        id: tabs
        anchors { top: parent.top; topMargin: 14; horizontalCenter: parent.horizontalCenter }
        width: parent.width - 40
        height: 34
        radius: Theme.radiusMd
        color: Theme.hover
        readonly property real tabWidth: (width - 6) / root.modes.length

        Rectangle {
            x: 3 + root.mode * tabs.tabWidth
            y: 3
            width: tabs.tabWidth
            height: parent.height - 6
            radius: Theme.radiusMd - 3
            color: Theme.track
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }
        Row {
            x: 3
            Repeater {
                model: root.modes.length
                Item {
                    required property int index
                    width: tabs.tabWidth
                    height: tabs.height
                    Label {
                        anchors.centerIn: parent
                        text: root.modes[parent.index].title
                        color: root.mode === parent.index ? Theme.text : Theme.subtext
                        font.pixelSize: Theme.textSm
                        font.weight: root.mode === parent.index ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.setMode(parent.index)
                    }
                }
            }
        }
    }

    // ── Labels ────────────────────────────────────────────────
    component Side: Column {
        id: side
        property var model
        property bool mirrored: false
        width: 146
        spacing: 2
        Repeater {
            model: side.model
            Rectangle {
                id: line
                required property string modelData
                readonly property bool on: root.selected === modelData
                width: side.width
                height: 27
                radius: Theme.radiusSm
                color: on ? Theme.selected : lineMouse.containsMouse ? Theme.hover : "transparent"
                Behavior on color { ColorAnimation { duration: 140 } }

                Cap {
                    id: cap
                    key: line.modelData
                    on: line.on
                    height: 21
                    anchors.verticalCenter: parent.verticalCenter
                    x: side.mirrored ? 3 : line.width - width - 3
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: side.mirrored ? cap.x + cap.width + 8 : 4
                    width: line.width - cap.width - 15
                    horizontalAlignment: side.mirrored ? Text.AlignLeft : Text.AlignRight
                    text: root.keys[line.modelData] ? root.keys[line.modelData][0] : ""
                    color: line.on ? Theme.text : Theme.subtext
                    font.pixelSize: Theme.textSm
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: lineMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: root.selected = line.modelData
                }
            }
        }
    }
    Side {
        x: 12
        anchors.verticalCenter: drawing.verticalCenter
        model: root.leftSide
    }
    Side {
        x: parent.width - width - 12
        anchors.verticalCenter: drawing.verticalCenter
        model: root.rightSide
        mirrored: true
    }

    // ── The controller ────────────────────────────────────────
    Item {
        id: drawing
        width: 240
        height: 160
        anchors { horizontalCenter: parent.horizontalCenter; top: tabs.bottom; topMargin: 56 }

        // Where each button is: [centre x, centre y, width, height, radius]
        readonly property var parts: [
            { id: "l2", at: [58, 4, 32, 12, 5] },     { id: "r2", at: [182, 4, 32, 12, 5] },
            { id: "l1", at: [58, 16, 40, 8, 4] },     { id: "r1", at: [182, 16, 40, 8, 4] },
            { id: "up", at: [56, 47, 11, 13, 3] },    { id: "down", at: [56, 73, 11, 13, 3] },
            { id: "left", at: [43, 60, 13, 11, 3] },  { id: "right", at: [69, 60, 13, 11, 3] },
            { id: "north", at: [184, 44, 17, 17, 9] }, { id: "south", at: [184, 76, 17, 17, 9] },
            { id: "west", at: [168, 60, 17, 17, 9] },  { id: "east", at: [200, 60, 17, 17, 9] },
            { id: "select", at: [80, 36, 5, 11, 3] }, { id: "start", at: [160, 36, 5, 11, 3] },
            { id: "ps", at: [120, 88, 15, 15, 8] }
        ]
        function isOn(id) { return root.held.includes(id) }
        function isSelected(id) { return root.selected === root._key(id) }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Theme.hover
                strokeColor: Theme.track
                strokeWidth: 1.5
                PathSvg { path: "M 62 22 C 48 22 39 29 34 43 L 13 112 C 7 134 17 150 33 149 C 46 148 54 138 63 122 C 68 113 73 110 81 110 L 159 110 C 167 110 172 113 177 122 C 186 138 194 148 207 149 C 223 150 233 134 227 112 L 206 43 C 201 29 192 22 178 22 Z" }
            }
        }

        // Touchpad
        Rectangle {
            x: 88; y: 28; width: 64; height: 34
            radius: 6
            color: Theme.hover
            border { width: 1; color: Theme.track }
        }

        Repeater {
            model: drawing.parts
            Rectangle {
                id: part
                required property var modelData
                readonly property bool on: drawing.isOn(modelData.id)
                readonly property bool lit: on || drawing.isSelected(modelData.id)
                x: modelData.at[0] - width / 2
                y: modelData.at[1] - height / 2
                width: modelData.at[2]
                height: modelData.at[3]
                radius: modelData.at[4]
                color: on ? Theme.accent : lit ? Theme.alpha(Theme.accent, 0.45) : Theme.track
                scale: on ? 0.86 : 1
                Behavior on color { ColorAnimation { duration: 110 } }
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

                Label {
                    visible: ["north", "south", "east", "west"].includes(part.modelData.id)
                    anchors.centerIn: parent
                    text: root.names[part.modelData.id] ?? ""
                    color: part.on ? Theme.base : Theme.text
                    font.pixelSize: 10
                }

                // A ring that spreads when it's pressed
                Rectangle {
                    id: ring
                    anchors.centerIn: parent
                    width: parent.width
                    height: parent.height
                    radius: parent.radius
                    color: "transparent"
                    border { width: 1.5; color: Theme.accent }
                    opacity: 0
                }
                ParallelAnimation {
                    id: ripple
                    NumberAnimation { target: ring; property: "scale"; from: 1; to: 2; duration: 380; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ring; property: "opacity"; from: 0.9; to: 0; duration: 380 }
                }
                onOnChanged: if (on) ripple.restart()

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -2
                    hoverEnabled: true
                    onEntered: { const k = root._key(part.modelData.id); if (root.keys[k]) root.selected = k }
                }
            }
        }

        // Sticks, which move along
        Repeater {
            model: [{ id: "leftStick", press: "l3", x: 88 }, { id: "rightStick", press: "r3", x: 152 }]
            Rectangle {
                id: well
                required property var modelData
                readonly property var at: !root.active ? [0, 0] : modelData.id === "leftStick" ? Controllers.leftStick : Controllers.rightStick
                readonly property bool on: root.held.includes(modelData.id) || root.held.includes(modelData.press)
                readonly property bool lit: on || root.selected === modelData.id || root.selected === modelData.press
                x: modelData.x - 16
                y: 92 - 16
                width: 32
                height: 32
                radius: 16
                color: Theme.base
                border { width: 1.5; color: lit ? Theme.accent : Theme.track }

                Rectangle {
                    width: 20
                    height: 20
                    radius: 10
                    x: 6 + well.at[0] * 7
                    y: 6 + well.at[1] * 7
                    color: well.on ? Theme.accent : well.lit ? Theme.alpha(Theme.accent, 0.45) : Theme.track
                    scale: root.held.includes(well.modelData.press) ? 0.8 : 1
                    Behavior on x { NumberAnimation { duration: 60 } }
                    Behavior on y { NumberAnimation { duration: 60 } }
                    Behavior on color { ColorAnimation { duration: 110 } }
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: {
                        const k = root.keys[well.modelData.id] ? well.modelData.id : well.modelData.press
                        if (root.keys[k]) root.selected = k
                    }
                }
            }
        }
    }

    // ── What the selected button does ─────────────────────────
    Rectangle {
        id: card
        anchors { left: parent.left; right: parent.right; bottom: footer.top; leftMargin: 20; rightMargin: 20; bottomMargin: 8 }
        height: 62
        radius: Theme.radiusMd
        color: Theme.hover

        readonly property string shownKey: root.mode + root.selected
        onShownKeyChanged: swap.restart()
        ParallelAnimation {
            id: swap
            NumberAnimation { target: cardContent; property: "opacity"; from: 0; to: 1; duration: 200 }
            NumberAnimation { target: cardShift; property: "y"; from: 6; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }

        Item {
            id: cardContent
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            transform: Translate { id: cardShift }

            Row {
                id: combo
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Cap { visible: root.mode === 0 && root.selected !== "ps"; key: "ps"; on: root.psHeld }
                Label {
                    visible: root.mode === 0 && root.selected !== "ps"
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+"
                    color: Theme.subtext
                }
                Cap { key: root.selected; on: true }
            }
            Column {
                anchors { left: combo.right; leftMargin: 14; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 2
                Label {
                    text: root.info ? root.info[0] : ""
                    font.weight: Font.DemiBold
                }
                Label {
                    width: parent.width
                    text: root.info ? root.info[1] : ""
                    color: Theme.subtext
                    font.pixelSize: Theme.textSm
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
        }
    }

    Label {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 10 }
        height: 18
        horizontalAlignment: Text.AlignHCenter
        text: root.psHeld ? "Practising: nothing happens for real here"
                          : "Press any button to try it   ·   " + root.names.l1 + " / " + root.names.r1 + " switch tabs   ·   " + root.names.east + " back"
        color: Theme.subtext
        font.pixelSize: Theme.textXs
    }
}
