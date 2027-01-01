import QtQuick 2.12
import org.asteroid.utils 1.0
import org.bolide.theme 1.0
import org.bolide.ui 1.0

// The on-screen keyboard of the whole watch. It covers the page it is typed
// for: Cancel and Done, the typed text, what can be chosen instead of typing
// on, and the keys.
//
//   Loader {
//       id: keyboard
//       anchors.fill: parent      // the whole screen
//       active: false
//       sourceComponent: Keyboard {
//           placeholder: "Title"
//           onAccepted: ...       // Done, or a quick swipe down: take `text`
//           onCancelled: ...      // Cancel, or a quick swipe to the right
//       }
//   }
//   keyboard.active = true; keyboard.item.begin("the text so far")
//
// A key is typed when the finger lifts, so a slip is corrected by sliding to
// the right key first. The finger hides the key, which is therefore shown in a
// bubble above it. Nothing runs while no finger is down.
//
// With bolide-dictation installed, sentences and searches can be spoken: the
// microphone key covers the keys with a KeyboardVoice until the phrase is
// written down. A spoken search that finds something is accepted at once.
Rectangle {
    id: board

    objectName: "keyboard"

    // "text": sentences; words, and the `phrases` of the caller, are offered.
    // "search": the caller offers `choices` for the text, and lists all of them
    // once it is accepted.
    // "password": every character as it is typed, and nothing offered.
    // "digits": a number.
    property string mode: "text"
    property alias text: input.text
    property alias cursor: input.cursorPosition
    property alias maxLength: input.maximumLength
    property string placeholder: ""
    property string cancelText: "Cancel"
    property string doneText: "Done"
    // Instead of `doneText` while there are more choices than are offered.
    property string allText: "See all"
    property bool canAccept: true
    // What is found for the text, best first: [{ text, detail }]
    property var choices: []
    // Says that there is none.
    property string noChoiceText: ""
    // Texts that were typed before or are likely: ["Meeting", ...]
    property var phrases: []

    property color accent: AppColors.accent
    property color textColor: AppColors.text
    property color dimColor: AppColors.textSoft
    property color chipColor: AppColors.buttonFill
    property color pressedColor: AppColors.buttonFillPressed
    property string fontFamily: UiScale.fontFamily || "Roboto Condensed"

    property bool round: DeviceSpecs.hasRoundScreen
    // 0: small letters, 1: the next letter is a capital, 2: all are.
    property int shift: 0
    // 0: letters, 1: digits, 2: more symbols.
    // Named so that it never hides a caller's "id: page".
    property int keysPage: 0
    // The space before the caret came with a chosen word.
    property bool spaced: false

    // What the finger is on: a part of `layout`, or "key", with its index.
    property string pressedPart: ""
    property int pressedIndex: -1

    signal accepted()
    signal cancelled()
    // One of `choices` was tapped.
    signal chosen(int index)

    readonly property bool offers: mode === "text" || mode === "search"
    readonly property bool dictates: offers && KeyboardState.dictation() !== null
    readonly property var layout: build(width, height, mode, keysPage, round, dictates)
    readonly property var keys: layout.keys
    readonly property var chips: offered(mode, text, cursor, choices, phrases)

    readonly property var letterRows: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    readonly property var digitRows: ["1234567890", "-/:;()$&@\"", ".,?!'"]
    readonly property var symbolRows: ["[]{}#%^*+=", "_\\|~<>`", ".,?!'"]

    color: "black"
    onVisibleChanged: register()
    Component.onCompleted: register()
    Component.onDestruction: {
        if (KeyboardState.board === board)
            KeyboardState.board = null
    }

    function register() {
        if (visible)
            KeyboardState.board = board
        else if (KeyboardState.board === board)
            KeyboardState.board = null
        if (!visible)
            voice.active = false
    }

    // Starts a new line of text.
    function begin(initial) {
        release()
        voice.active = false
        keysPage = 0
        text = initial || ""
        cursor = text.length
        shift = 0
        spaced = false
        autoShift()
    }

    // ---- Editing -------------------------------------------------------

    function autoShift() {
        if (shift !== 2)
            shift = (mode === "text" && /(^|[.!?] )$/.test(text.slice(0, cursor)))
                || (mode === "search" && text === "") ? 1 : 0
    }

    function insert(added) {
        // A chosen word brings its space along, which does not belong here.
        if (spaced && /^[.,?!:;]/.test(added))
            erase()
        spaced = false
        var at = cursor
        var length = text.length
        input.insert(at, added)
        cursor = at + text.length - length
        autoShift()
    }

    function erase() {
        spaced = false
        if (cursor === 0)
            return
        var at = cursor - 1
        input.remove(at, at + 1)
        cursor = at
        autoShift()
    }

    function type(key) {
        if (key.kind === "char") {
            insert(shown(key))
            // An apostrophe is followed by letters.
            if (keysPage && key.id === "'" && mode !== "password")
                keysPage = 0
        } else if (key.kind === "space") {
            if (mode === "password")
                insert(" ")
            else if (cursor > 0 && text.charAt(cursor - 1) !== " ")
                insert(" ")
            if (mode !== "password")
                keysPage = 0
        } else if (key.kind === "shift") {
            var now = Date.now()
            if (shift === 2)
                shift = 0
            else
                shift = now - touch.shiftedAt < 400 ? 2 : shift ? 0 : 1
            touch.shiftedAt = now
        } else if (key.kind === "page") {
            keysPage = key.page
        } else if (key.kind === "voice") {
            voice.active = true
        }
    }

    // Puts a spoken phrase, which comes as a sentence, where the caret is.
    function say(phrase) {
        phrase = phrase.trim()
        if (mode === "search") {
            text = phrase.replace(/[.,?!]+$/, "")
            cursor = text.length
            autoShift()
            return
        }
        var before = text.slice(0, cursor)
        // One sentence is most often a title.
        if (!/[.?!]/.test(before + phrase.slice(0, -1)))
            phrase = phrase.replace(/\.$/, "")
        if (!/(^|[.?!])\s*$/.test(before) && words.item) {
            phrase = phrase.replace(/^[A-Za-z']+/, function(word) {
                return words.item.written(word.toLowerCase()) || word
            })
        }
        var after = text.slice(cursor)
        var more = after === "" || /^[A-Za-z0-9]/.test(after)
        insert((/\S$/.test(before) ? " " : "") + phrase + (more ? " " : ""))
        spaced = more
    }

    function back() {
        if (voice.active)
            voice.active = false
        else
            cancelled()
    }

    // A swipe down. Where nothing is offered, Done sends a password or a code,
    // which takes a tap on it.
    function hide() {
        if (voice.active)
            voice.active = false
        else if (canAccept)
            accepted()
    }

    function shown(key) {
        return shift && key.kind === "char" ? key.id.toUpperCase() : key.label
    }

    // ---- What is offered -----------------------------------------------

    function offered(mode, text, cursor, choices, phrases) {
        var found = []
        var i
        if (mode === "search") {
            for (i = 0; i < choices.length && i < 2; ++i)
                found.push({ text: choices[i].text, detail: choices[i].detail || "" })
            return found
        }
        if (mode !== "text")
            return found

        var before = text.slice(0, cursor)
        var after = text.slice(cursor)
        for (i = 0; !after && i < phrases.length && found.length < (text ? 1 : 2); ++i) {
            if (phrases[i].length > text.length
                    && phrases[i].toLowerCase().indexOf(text.toLowerCase()) === 0)
                found.push({ text: phrases[i], detail: "", from: 0, word: false })
        }
        var word = /[A-Za-z][A-Za-z']*$/.exec(before)
        if (word && !/^[A-Za-z']/.test(after) && words.item) {
            var better = words.item.complete(word[0], 2)
            for (i = 0; i < better.length && found.length < 2; ++i) {
                if (!found.length || found[0].text !== better[i])
                    found.push({ text: better[i], detail: "", from: word.index, word: true })
            }
        }
        return found
    }

    function take(index) {
        var chip = chips[index]
        if (!chip)
            return
        if (mode === "search") {
            chosen(index)
            return
        }
        var at = cursor
        input.remove(chip.from, at)
        cursor = chip.from
        var more = chip.word && text.charAt(cursor) !== " "
        insert(chip.text + (more ? " " : ""))
        spaced = more
    }

    Loader {
        id: words
        active: board.mode === "text"
        asynchronous: true
        source: "KeyboardWords.qml"
    }

    // ---- Where everything is -------------------------------------------

    function rows(mode, page, dictates) {
        function chars(labels) {
            return labels.split("").map(function(c) {
                return { kind: "char", id: c, label: c, units: 1 }
            })
        }
        if (mode === "digits")
            return [chars("123"), chars("456"), chars("789"), chars("0")]
        var texts = page === 0 ? letterRows : page === 1 ? digitRows : symbolRows
        var last = [
            page === 0 ? { kind: "shift", id: "shift", label: "", units: 1 }
                : { kind: "page", id: "more", units: 1,
                    label: page === 1 ? "#+=" : "123", page: 3 - page },
            { kind: "space", id: "space", label: "SPACE",
              units: dictates ? 2 : 2.6 },
            { kind: "page", id: "page", label: page ? "ABC" : "123",
              page: page ? 0 : 1, units: 1 }
        ]
        if (dictates)
            last.splice(2, 0, { kind: "voice", id: "voice", label: "", units: 1 })
        return texts.map(chars).concat([last])
    }

    // All parts from the size of the screen alone. The touched cells of the
    // keys leave no gap and reach the edges; `middle` is where a key is drawn.
    function build(w, h, mode, page, round, dictates) {
        var none = { x: 0, y: 0, w: 10, h: 10 }
        var out = { bar: none, line: none, back: none, offers: null,
                    keys: [], keysTop: h, font: 10 }
        if (w <= 0 || h <= 0)
            return out
        var edge = Math.round(w * 0.012)
        var radius = Math.min(w, h) / 2

        // The part of the screen that is visible from Y1 to Y2.
        function room(y1, y2) {
            if (!round)
                return { l: edge, r: w - edge }
            var away = Math.max(Math.abs(y1 - h / 2), Math.abs(y2 - h / 2))
            var half = Math.sqrt(Math.max(0, radius * radius - away * away)) - edge
            return { l: w / 2 - half, r: w / 2 + half }
        }

        var offers = mode === "text" || mode === "search"
        var top = round ? h / 2 - radius * 0.84 : 0
        var bottom = round ? h / 2 + radius * 0.9 : h
        var unit = (bottom - top) / (offers ? 7.75 : 6.9)
        var y = top
        function part(units) {
            var box = { y: Math.round(y), h: Math.round(y + units * unit) - Math.round(y) }
            y += units * unit
            var visible = room(box.y + box.h * 0.2, box.y + box.h * 0.8)
            box.x = Math.ceil(visible.l)
            box.w = Math.floor(visible.r) - box.x
            return box
        }

        out.bar = part(0.95)
        out.line = part(0.95)
        out.offers = offers ? part(0.95) : null
        out.keysTop = Math.round(y)
        out.back = { x: out.line.x + out.line.w - Math.round(w * 0.17), y: out.line.y,
                     w: Math.round(w * 0.17), h: out.line.h }

        var specs = rows(mode, page, dictates)
        var pitch = 0
        for (var r = 0; r < specs.length; ++r) {
            var box = part(r < 3 || mode === "digits" ? 1.24 : 1.18)
            var units = 0
            for (var i = 0; i < specs[r].length; ++i)
                units += specs[r][i].units
            var width = box.w / units
            if (r === 0)
                pitch = width
            else if (r < 3)
                width = Math.min(width, pitch * 1.25)
            if (mode === "digits")
                width = pitch
            var x = (w - width * units) / 2
            for (i = 0; i < specs[r].length; ++i) {
                var key = specs[r][i]
                var right = x + width * key.units
                key.middle = (x + right) / 2
                key.x = i ? Math.round(x) : 0
                key.w = (i < specs[r].length - 1 ? Math.round(right) : w) - key.x
                key.y = box.y
                key.h = r < specs.length - 1 ? box.h : h - box.y
                key.centre = box.y + box.h / 2
                key.pitch = width
                out.keys.push(key)
                x = right
            }
        }
        out.font = Math.round(Math.min(unit * (mode === "digits" ? 0.72 : 0.68),
                                       pitch * 0.95))
        return out
    }

    function keyAt(x, y) {
        var best = -1
        for (var i = 0; i < keys.length && y >= keys[i].y; ++i) {
            if (best < 0 || keys[i].y > keys[best].y || x >= keys[i].x)
                best = i
        }
        return best
    }

    // The part of the keyboard at a point, as [part, index].
    function partAt(x, y) {
        if (voice.active)
            return [x < width / 2 && y < layout.line.y ? "cancel" : "voice", 0]
        if (y >= layout.keysTop)
            return ["key", keyAt(x, y)]
        if (layout.offers && y >= layout.offers.y) {
            var index = chips.length > 1 && x > width / 2 ? 1 : 0
            return chips.length ? ["chip", index] : ["", -1]
        }
        if (y >= layout.line.y)
            return x >= layout.back.x ? ["back", 0] : ["line", 0]
        return x < width / 2 ? ["cancel", 0] : ["done", 0]
    }

    function release() {
        pressedPart = ""
        pressedIndex = -1
    }

    // ---- What is drawn -------------------------------------------------

    Repeater {
        model: [
            { part: "cancel", text: board.cancelText },
            { part: "done", text: board.mode === "search"
                && board.choices.length > board.chips.length
                ? board.allText : board.doneText }
        ]

        Text {
            readonly property bool done: index === 1
            readonly property real side: board.round ? board.width * 0.03
                                                     : board.width * 0.05

            objectName: "keyboard_" + modelData.part
            x: done ? board.width / 2 : board.layout.bar.x + side
            y: board.layout.bar.y
            width: board.layout.bar.x + board.layout.bar.w - side - board.width / 2
            height: board.layout.bar.h
            text: modelData.text
            color: !done ? board.textColor
                : board.canAccept ? board.accent : board.dimColor
            visible: !done || !voice.active
            opacity: board.pressedPart === modelData.part
                || (done && !board.canAccept) ? 0.5 : 1
            font.family: board.fontFamily
            font.pixelSize: height * 0.54
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: height * 0.35
            horizontalAlignment: done ? Text.AlignRight : Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }

    Item {
        id: line

        readonly property real caret: Math.max(2, Math.round(height * 0.06))

        x: board.layout.line.x + (board.round ? 0 : board.width * 0.04)
        y: board.layout.line.y
        width: board.layout.back.x - x
        height: board.layout.line.h
        clip: true

        // It never gets the focus: that would call for another keyboard.
        TextInput {
            id: input
            objectName: "keyboardText"
            width: parent.width - 2 * line.caret
            height: parent.height
            readOnly: true
            activeFocusOnPress: false
            maximumLength: 120
            color: board.textColor
            font.family: board.fontFamily
            font.pixelSize: line.height * 0.58
            verticalAlignment: TextInput.AlignVCenter
        }

        // A steady caret: a blinking one would keep the screen drawing.
        Rectangle {
            objectName: "keyboardCaret"
            x: input.cursorRectangle.x
            y: parent.height * 0.16
            width: line.caret
            height: parent.height * 0.68
            color: board.accent
        }

        Text {
            visible: input.text === ""
            x: line.caret + 4
            width: parent.width - x
            height: parent.height
            text: board.placeholder
            color: board.dimColor
            font: input.font
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }

    Image {
        visible: !voice.active
        anchors.centerIn: backPlace
        width: Math.round(board.layout.back.h * 0.66)
        height: width
        sourceSize: Qt.size(width, height)
        source: "keyboard-backspace.svg"
        opacity: board.pressedPart === "back" ? 1 : input.text === "" ? 0.35 : 0.8
    }
    Item {
        id: backPlace
        objectName: "keyboard_back"
        x: board.layout.back.x
        y: board.layout.back.y
        width: board.layout.back.w
        height: board.layout.back.h
    }

    Text {
        objectName: "keyboardNoChoice"
        visible: board.mode === "search" && board.text !== ""
            && !board.chips.length
        anchors.horizontalCenter: parent.horizontalCenter
        y: board.layout.offers ? board.layout.offers.y : 0
        height: board.layout.line.h
        text: board.noChoiceText
        color: board.dimColor
        font.family: board.fontFamily
        font.pixelSize: height * 0.5
        verticalAlignment: Text.AlignVCenter
    }

    Repeater {
        model: board.layout.offers ? 2 : 0

        Rectangle {
            readonly property var chip: board.chips[index] || null
            readonly property var box: board.layout.offers
            readonly property bool alone: board.chips.length === 1
            readonly property real gap: board.width * 0.012

            objectName: "keyboard_chip" + index
            visible: !!chip
            x: index ? board.width / 2 + gap / 2 : box.x
            y: box.y + gap
            width: alone ? box.w : (box.w - gap) / 2
            height: box.h - 2 * gap
            radius: height * 0.3
            color: board.pressedPart === "chip" && board.pressedIndex === index
                ? board.pressedColor : board.chipColor

            Text {
                id: chipText
                x: parent.width * 0.04
                width: parent.width - 2 * x
                height: detail.text ? parent.height * 0.6 : parent.height
                text: parent.chip ? parent.chip.text : ""
                color: board.textColor
                font.family: board.fontFamily
                font.pixelSize: parent.height * (detail.text ? 0.48 : 0.6)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: parent.height * 0.4
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            Text {
                id: detail
                objectName: "detail"
                x: chipText.x
                y: parent.height * 0.57
                width: chipText.width
                height: parent.height * 0.38
                text: parent.chip ? parent.chip.detail : ""
                color: board.dimColor
                font.family: board.fontFamily
                font.pixelSize: parent.height * 0.32
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }
    }

    Repeater {
        model: board.keys

        Item {
            readonly property bool pressed: board.pressedPart === "key"
                && board.pressedIndex === index
            readonly property bool wide: modelData.kind !== "char"

            objectName: "key_" + modelData.id
            x: modelData.x
            y: modelData.y
            width: modelData.w
            height: modelData.h

            Rectangle {
                visible: parent.wide && parent.pressed
                anchors {
                    fill: parent
                    margins: 3
                }
                radius: height * 0.3
                color: board.pressedColor
            }
            Text {
                visible: modelData.label !== ""
                x: modelData.middle - modelData.x - width / 2
                y: modelData.centre - modelData.y - height / 2
                text: board.shown(modelData)
                color: parent.pressed && !parent.wide ? board.accent : board.textColor
                font.family: board.fontFamily
                font.pixelSize: board.layout.font * (parent.wide ? 0.72 : 1)
            }
            Image {
                visible: modelData.kind === "shift" || modelData.kind === "voice"
                width: Math.round(board.layout.font * 1.05)
                height: width
                sourceSize: Qt.size(width, height)
                x: modelData.middle - modelData.x - width / 2
                y: modelData.centre - modelData.y - height / 2
                source: !visible ? ""
                    : modelData.kind === "voice" ? "keyboard-microphone.svg"
                    : board.shift === 2 ? "keyboard-shift-lock.svg"
                    : board.shift ? "keyboard-shift-on.svg" : "keyboard-shift.svg"
            }
        }
    }

    Rectangle {
        id: bubble

        readonly property var key: board.pressedPart === "key"
            && board.pressedIndex >= 0 ? board.keys[board.pressedIndex] : null

        objectName: "keyboardBubble"
        visible: !!key && key.kind === "char"
        width: Math.round(height * 0.95)
        height: Math.round(board.layout.line.h * 1.3)
        x: key ? Math.max(2, Math.min(key.middle - width / 2,
                                      board.width - width - 2)) : 0
        y: key ? Math.max(2, key.y - height - 4) : 0
        radius: height * 0.24
        color: "#f2f2f7"

        Text {
            anchors.centerIn: parent
            text: bubble.key ? board.shown(bubble.key) : ""
            color: "black"
            font.family: board.fontFamily
            font.pixelSize: bubble.height * 0.72
        }
    }

    Loader {
        id: voice
        y: board.layout.line.y + board.layout.line.h
        width: board.width
        height: board.height - y
        active: false
        sourceComponent: KeyboardVoice { keyboard: board }
    }
    Connections {
        target: voice.item
        function onSaid(phrase) {
            board.say(phrase)
            voice.active = false
            if (board.mode === "search" && board.chips.length && board.canAccept)
                board.accepted()
        }
        function onClosed() { voice.active = false }
    }

    // ---- The finger ----------------------------------------------------

    // Backspace repeats while it is held down.
    Timer {
        id: repeatTimer
        objectName: "keyboardRepeat"
        interval: 400
        repeat: true
        running: board.visible && board.pressedPart === "back"
        onRunningChanged: interval = 400
        onTriggered: {
            interval = 70
            touch.repeated = true
            board.erase()
        }
    }

    MouseArea {
        id: touch
        objectName: "keyboardTouch"

        property string startPart: ""
        property int startIndex: -1
        property real startX: 0
        property real startY: 0
        property real startedAt: 0
        property real shiftedAt: 0
        property bool repeated: false

        anchors.fill: parent
        preventStealing: true

        function placeCaret(x) {
            board.cursor = input.positionAt(x - line.x, input.height / 2)
            board.autoShift()
        }

        onPressed: {
            var part = board.partAt(mouse.x, mouse.y)
            startPart = part[0]
            startIndex = part[1]
            startX = mouse.x
            startY = mouse.y
            startedAt = Date.now()
            repeated = false
            board.pressedPart = part[0]
            board.pressedIndex = part[1]
            if (startPart === "line")
                placeCaret(mouse.x)
        }
        onPositionChanged: {
            if (startPart === "line") {
                placeCaret(mouse.x)
            } else if (startPart === "key") {
                board.pressedIndex = board.keyAt(mouse.x, mouse.y)
            } else if (startPart) {
                var part = board.partAt(mouse.x, mouse.y)
                var on = part[0] === startPart && part[1] === startIndex
                board.pressedPart = on ? startPart : ""
                board.pressedIndex = on ? startIndex : -1
            }
        }
        onReleased: {
            var part = board.pressedPart
            var index = board.pressedIndex
            board.release()
            var across = mouse.x - startX
            var down = mouse.y - startY
            var quick = Date.now() - startedAt < 400
            if (quick && startPart !== "line" && across > width * 0.4
                    && Math.abs(down) < across * 0.4)
                board.back()
            else if (quick && board.offers && down > height * 0.4
                    && Math.abs(across) < down * 0.4)
                board.hide()
            else if (part === "voice")
                voice.item.tap()
            else if (part === "key" && index >= 0)
                board.type(board.keys[index])
            else if (part === "chip")
                board.take(index)
            else if (part === "back" && !repeated)
                board.erase()
            else if (part === "cancel")
                board.back()
            else if (part === "done" && board.canAccept)
                board.accepted()
        }
        onCanceled: board.release()
    }
}
