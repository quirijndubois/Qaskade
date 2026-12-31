import QtQuick
import "../"
import "../components"

// On-screen keyboard for game controllers (and the mouse). Types through a
// virtual keyboard device (scripts/gamepad.py), so it works in every app and
// in the shell's own panels. shell.qml puts it in a window that never takes
// the keyboard focus: what you type goes to whatever had it.
Item {
    id: root

    property bool open: false
    signal closeRequested()

    signal emojiRequested()

    // Where it is on the screen: 0 left / top, 1 right / bottom. The right stick
    // (-1 to 1 each way) moves it, the Up / Down key jumps to the other end.
    property real posX: 0.5
    property real posY: 1
    property real stickX: 0
    property real stickY: 0
    readonly property bool low: posY > 0.5

    property int row: 1
    property int col: 0
    // "abc", "123", "sym" (more symbols) or "fn" (function keys, modifiers, …)
    property string page: "abc"
    // Modifiers: 1 for the next key only, 2 locked. Locked shift is caps lock.
    property var mods: ({ shift: 0, ctrl: 0, alt: 0, super: 0 })

    readonly property int gap: 6
    readonly property real unit: Math.min(58, (width - 40 - 32 + gap) / columns - gap)
    readonly property int columns: 11
    readonly property real cardWidth: columns * (unit + gap) - gap + 32
    readonly property real cardHeight: 4 * (keyHeight + gap) - gap + 32 + hint.height + 10
    readonly property alias card: card

    // Space it can move in
    readonly property int margin: 16
    readonly property int minY: Theme.barHeight + 12
    readonly property real roomX: Math.max(1, width - cardWidth - 2 * margin)
    readonly property real roomY: Math.max(1, height - cardHeight - minY - margin)

    FrameAnimation {
        running: root.open && (root.stickX !== 0 || root.stickY !== 0)
        onTriggered: {
            jump.stop()
            // Slow near the middle, for precision
            const step = v => v * Math.abs(v) * 1300 * Math.min(frameTime, 0.05)
            root.posX = Math.max(0, Math.min(1, root.posX + step(root.stickX) / root.roomX))
            root.posY = Math.max(0, Math.min(1, root.posY + step(root.stickY) / root.roomY))
        }
    }
    NumberAnimation { id: jump; target: root; property: "posY"; duration: 220; easing.type: Easing.InOutCubic }

    // 0 off the screen, 1 in place
    property real shown: open ? 1 : 0
    Behavior on shown {
        NumberAnimation {
            duration: root.open ? 150 : 110
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
        }
    }

    // A key was typed (its Linux name) or pressed (modifiers and such)
    signal tapped(string id)

    readonly property int keyHeight: 48

    // One grid for every page: 11 columns, only the space bar is wider.
    // l: label, s: with shift, k: Linux key name, sh: always (not) with shift,
    // mod / act: a modifier / something else than typing, w: width in columns
    readonly property var rows: {
        const names = { "-": "MINUS", "=": "EQUAL", "[": "LEFTBRACE", "]": "RIGHTBRACE", "\\": "BACKSLASH", ";": "SEMICOLON",
                        "'": "APOSTROPHE", "`": "GRAVE", ",": "COMMA", ".": "DOT", "/": "SLASH" }
        const plain = "`1234567890-=[]\\;',./", high = "~!@#$%^&*()_+{}|:\"<>?"
        const symbols = t => t.split("").map(c => {
            const i = high.indexOf(c), base = i >= 0 ? plain[i] : c
            return { l: c, k: "KEY_" + (names[base] || base), sh: i >= 0 }
        })
        const letters = t => t.split("").map(c => ({ l: c, s: c.toUpperCase(), k: "KEY_" + c.toUpperCase() }))
        const key = (l, k) => ({ l, k: "KEY_" + k })
        const back = key("⌫", "BACKSPACE"), enter = key("⏎", "ENTER")
        const mod = (l, name) => ({ l, mod: name })
        const go = (l, page) => ({ l, act: page })

        const top = page === "abc" ? [
            letters("qwertyuiop").concat([back]),
            letters("asdfghjkl").concat(symbols("'"), [enter]),
            [mod("⇧", "shift")].concat(letters("zxcvbnm"), symbols(",.?"))
        ] : page === "123" ? [
            symbols("1234567890").concat([back]),
            symbols("!@#$%&*()-").concat([enter]),
            [go("#+=", "sym")].concat(symbols("_=+/:;\",.?"))
        ] : page === "sym" ? [
            symbols("[]{}<>\\|^~").concat([back]),
            symbols("`'\":;-_=+/").concat([enter]),
            [go("123", "123")].concat(symbols("!?,.@#&*()"))
        ] : [
            [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map(n => key("F" + n, "F" + n)).concat([back]),
            [key("F11", "F11"), key("F12", "F12"), key("Ins", "INSERT"), key("Del", "DELETE"), key("Home", "HOME"), key("End", "END"),
             key("PgUp", "PAGEUP"), key("PgDn", "PAGEDOWN"), key("↑", "UP"), key("Menu", "COMPOSE"), enter],
            [mod("⇧", "shift"), mod("Ctrl", "ctrl"), mod("Super", "super"), mod("Alt", "alt"), key("Esc", "ESC"), key("Tab", "TAB"),
             key("PrtSc", "SYSRQ"), key("←", "LEFT"), key("↓", "DOWN"), key("→", "RIGHT"), key("Pause", "PAUSE")]
        ]
        return top.concat([[page === "abc" || page === "fn" ? go("123", "123") : go("ABC", "abc"),
            page === "fn" ? go("ABC", "abc") : { l: "Fn", act: "fn", showMods: true },
            { l: "emoji", icon: "smile", act: "emoji" },
            { l: "Space", k: "KEY_SPACE", w: 5 },
            { l: "move", act: "move" }, key("←", "LEFT"), key("→", "RIGHT")]])
    }

    onOpenChanged: {
        if (!open) return
        row = 1
        col = 0
        page = "abc"
        _aim = -1
        mods = { shift: 0, ctrl: 0, alt: 0, super: 0 }
    }

    function cycleMod(name) { mods = Object.assign({}, mods, { [name]: (mods[name] + 1) % 3 }) }

    // Whether a key gets shift with the modifiers as they are. Caps lock is for
    // letters, and for keys without a character (selecting with the arrows).
    function shifted(key) {
        return key.sh !== undefined ? key.sh : mods.shift > 0
    }

    // The modifiers waiting for a key, for the pages that don't show them
    readonly property string heldMods: ["ctrl", "alt", "super"].filter(m => mods[m] > 0)
        .map(m => m[0].toUpperCase() + m.slice(1)).join("+")

    function type(name, shift) {
        const held = ["ctrl", "alt", "super"].filter(m => mods[m] > 0)
        if (shift === undefined ? mods.shift > 0 : shift) held.push("shift")
        Controllers.typeKey(name, held)
        tapped(name)
        const left = {}
        for (const m in mods) left[m] = mods[m] === 2 ? 2 : 0
        mods = left
    }

    function press(key) {
        if (!key.k) tapped(key.mod || key.act)
        if (key.mod) cycleMod(key.mod)
        else if (key.act === "move") { jump.to = low ? 0 : 1; jump.restart() }
        else if (key.act === "emoji") emojiRequested()
        else if (key.act) page = key.act
        else type(key.k, shifted(key))
    }

    // Row and column change one after the other, so there may be no such key for a moment
    readonly property var selected: rows[row][col] ?? rows[row][0]

    function _span(key) { return key.w || 1 }
    // Left edge of a key, in pixels
    function _left(r, c) {
        let x = 0
        for (let i = 0; i < Math.min(c, rows[r].length); i++) x += _span(rows[r][i])
        return x * (unit + gap)
    }
    function _width(key) { return _span(key) * (unit + gap) - gap }

    // Middle of a key, in columns from the left
    function _middle(r, c) {
        let x = 0
        for (let i = 0; i < c; i++) x += _span(rows[r][i])
        return x + _span(rows[r][c]) / 2
    }

    // Column to go back to after crossing the wide space bar
    property real _aim: -1
    function _moveRow(step) {
        const from = _aim >= 0 ? _aim : _middle(row, col)
        const to = (row + step + rows.length) % rows.length
        let best = 0
        for (let i = 1; i < rows[to].length; i++)
            if (Math.abs(_middle(to, i) - from) < Math.abs(_middle(to, best) - from)) best = i
        // Anywhere over the space bar is the space bar
        let x = 0
        for (let i = 0; i < rows[to].length; i++) {
            if (from >= x && from < x + _span(rows[to][i])) best = i
            x += _span(rows[to][i])
        }
        row = to
        col = best
        _aim = from
    }

    // `repeat`: the button is being held
    function padKey(name, repeat) {
        const key = rows[row][col]
        if (name === "up") _moveRow(-1)
        else if (name === "down") _moveRow(1)
        else if (name === "left" || name === "right") {
            const n = rows[row].length
            col = (col + (name === "left" ? n - 1 : 1)) % n
            _aim = -1
        }
        else if (name === "accept") { if (!repeat || key.k) press(key) }
        else if (name === "back") closeRequested()
        else if (name === "west") type("KEY_BACKSPACE")
        else if (name === "top") type("KEY_SPACE")
        else if (name === "pageUp") type("KEY_LEFT")
        else if (name === "pageDown") type("KEY_RIGHT")
        else if (name === "volumeDown") cycleMod("shift")
        else if (name === "leftStick") page = page === "abc" ? "123" : page === "fn" ? "abc" : "fn"
        else if (name === "volumeUp" || name === "apps") type("KEY_ENTER")
    }

    // Slides in over the nearest of the top and bottom edges
    Item {
        id: card
        readonly property real restY: root.minY + root.posY * root.roomY
        width: root.cardWidth
        height: root.cardHeight
        x: root.margin + root.posX * root.roomX
        y: root.low ? restY + (1 - root.shown) * (root.height - restY)
                    : restY - (1 - root.shown) * (restY + height)
        opacity: Math.min(1, root.shown * 1.6)

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusLg
            color: Theme.base
            border.width: 1
            border.color: Theme.hairline
        }

        // New keys rise in when the page changes
        Connections {
            target: root
            function onPageChanged() { if (root.shown > 0.5) pageIn.restart() }
        }
        ParallelAnimation {
            id: pageIn
            NumberAnimation { target: keys; property: "opacity"; from: 0; to: 1; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: rise; property: "y"; from: 8; to: 0; duration: 120; easing.type: Easing.OutCubic }
        }

        // The selected key; glides from one to the next
        Rectangle {
            id: highlight
            x: 16 + root._left(root.row, root.col)
            y: 16 + root.row * (root.keyHeight + root.gap)
            width: root._width(root.selected)
            height: root.keyHeight
            radius: Theme.radiusSm
            color: Theme.accent

            // In place at once when it opens
            readonly property bool glide: root.open && root.shown > 0.5
            Behavior on x     { enabled: highlight.glide; NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
            Behavior on y     { enabled: highlight.glide; NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }
            Behavior on width { enabled: highlight.glide; NumberAnimation { duration: 60; easing.type: Easing.OutCubic } }

            Connections {
                target: root
                function onTapped(id) {
                    const k = root.selected
                    if (id === (k.k || k.mod || k.act)) highlightBounce.restart()
                }
            }
            SequentialAnimation {
                id: highlightBounce
                NumberAnimation { target: highlight; property: "scale"; to: 0.9; duration: 25; easing.type: Easing.OutQuad }
                NumberAnimation { target: highlight; property: "scale"; to: 1; duration: 130; easing.type: Easing.OutBack; easing.overshoot: 2.5 }
            }
        }

        Column {
            id: keys
            transform: Translate { id: rise }
            x: 16
            y: 16
            spacing: root.gap

            Repeater {
                model: root.rows

                Row {
                    id: keyRow
                    required property var modelData
                    required property int index
                    spacing: root.gap

                    Repeater {
                        model: keyRow.modelData

                        Rectangle {
                            id: cap
                            required property var modelData
                            required property int index
                            readonly property bool current: root.row === keyRow.index && root.col === index
                            readonly property int held: modelData.mod ? root.mods[modelData.mod]
                                                      : modelData.showMods && root.heldMods !== "" ? 1 : 0

                            width: root._width(modelData)
                            height: root.keyHeight
                            radius: Theme.radiusSm
                            color: current ? "transparent" : held > 0 ? Theme.track : mouse.containsMouse ? Theme.selected : Theme.hover

                            Behavior on color { ColorAnimation { duration: 60 } }

                            // Bounces and lights up when typed, also with a shortcut like □
                            Connections {
                                target: root
                                function onTapped(id) {
                                    if (id === (cap.modelData.k || cap.modelData.mod || cap.modelData.act)) bounce.restart()
                                }
                            }
                            ParallelAnimation {
                                id: bounce
                                SequentialAnimation {
                                    NumberAnimation { target: cap; property: "scale"; to: 0.9; duration: 25; easing.type: Easing.OutQuad }
                                    NumberAnimation { target: cap; property: "scale"; to: 1; duration: 130; easing.type: Easing.OutBack; easing.overshoot: 2.5 }
                                }
                                NumberAnimation { target: flash; property: "opacity"; from: 0.35; to: 0; duration: 300; easing.type: Easing.OutQuad }
                            }
                            Rectangle {
                                id: flash
                                anchors.fill: parent
                                radius: parent.radius
                                color: Theme.accent
                                opacity: 0
                            }

                            // Locked, until pressed again
                            Rectangle {
                                visible: width > 0
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 5 }
                                width: cap.held === 2 ? 14 : 0
                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                height: 2
                                radius: 1
                                color: cap.current ? Theme.base : Theme.accent
                            }

                            Icon {
                                visible: !!cap.modelData.icon
                                anchors.centerIn: parent
                                name: cap.modelData.icon || ""
                                color: cap.current ? Theme.base : Theme.text
                                Behavior on color { ColorAnimation { duration: 60 } }
                            }

                            Label {
                                visible: !cap.modelData.icon
                                anchors.centerIn: parent
                                text: cap.modelData.act === "move" ? (root.low ? "Up" : "Down")
                                    : cap.modelData.showMods && root.heldMods !== "" ? root.heldMods
                                    : cap.modelData.s && root.shifted(cap.modelData) ? cap.modelData.s : cap.modelData.l
                                color: cap.current ? Theme.base : Theme.text
                                Behavior on color { ColorAnimation { duration: 60 } }
                                font.pixelSize: text.length > 1 ? Theme.textSm : Theme.textLg
                                width: Math.min(implicitWidth, cap.width - 6)
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 8
                            }

                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: {
                                    root.row = keyRow.index
                                    root.col = cap.index
                                    root._aim = -1
                                    root.press(cap.modelData)
                                    if (cap.modelData.k) { repeat.interval = 400; repeat.restart() }
                                }
                                onReleased: repeat.stop()
                                onCanceled: repeat.stop()
                            }
                            Timer {
                                id: repeat
                                repeat: true
                                onTriggered: {
                                    if (!mouse.pressed || !root.open) { stop(); return }
                                    interval = 60
                                    root.press(cap.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        Label {
            id: hint
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 12 }
            horizontalAlignment: Text.AlignHCenter
            readonly property bool xbox: Controllers.pads.length > 0 && /x-?box/i.test(Controllers.pads[0].name)
            text: xbox ? "A type   X delete   Y space   LT shift   RT enter   LS click 123   right stick move   B close"
                       : "✕ type   □ delete   △ space   L2 shift   R2 enter   L3 123 / Fn   right stick move   ○ close"
            color: Theme.subtext
            font.pixelSize: Theme.textSm
        }
    }
}
