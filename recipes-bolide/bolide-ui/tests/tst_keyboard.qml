import QtQuick 2.12
import QtTest 1.2
import org.asteroid.utils 1.0
import org.bolide.ui 1.0

Item {
    id: root

    width: 360
    height: 360

    Component {
        id: boards

        Keyboard {
            width: root.width
            height: root.height
        }
    }

    SignalSpy { id: accepted; signalName: "accepted" }
    SignalSpy { id: cancelled; signalName: "cancelled" }
    SignalSpy { id: chosen; signalName: "chosen" }

    TestCase {
        id: testCase

        name: "Keyboard"
        when: windowShown

        property var board: null

        function open(round, properties, text) {
            DeviceSpecs.hasRoundScreen = !!round
            root.width = round ? 360 : 320
            board = boards.createObject(root, properties || {})
            verify(board)
            accepted.target = cancelled.target = chosen.target = board
            accepted.clear()
            cancelled.clear()
            chosen.clear()
            board.begin(text || "")
        }

        function cleanup() {
            if (board)
                board.destroy()
            board = null
            wait(0)
            compare(KeyboardState.open, false)
        }

        function key(id) {
            var item = findChild(board, "key_" + id)
            verify(item, id)
            return item
        }

        function tapAt(x, y) {
            mousePress(board, x, y)
            mouseRelease(board, x, y)
        }

        function tap(id) {
            var item = key(id)
            var at = item.mapToItem(board, item.width / 2, item.height / 2)
            tapAt(at.x, at.y)
        }

        function tapPart(name) {
            var item = findChild(board, "keyboard_" + name)
            verify(item && item.visible, name)
            var at = item.mapToItem(board, item.width * (name === "done" ? 0.8 : 0.3),
                                    item.height / 2)
            tapAt(at.x, at.y)
        }

        // Types TEXT as a person would, on whichever page a character is.
        function typeText(text) {
            for (var i = 0; i < text.length; ++i) {
                var c = text.charAt(i)
                if (c === " ") {
                    tap("space")
                    continue
                }
                var small = c.toLowerCase()
                var page = /[a-z]/.test(small) ? 0
                    : board.digitRows.join("").indexOf(c) >= 0 ? 1 : 2
                for (var tries = 0; board.keysPage !== page && tries < 3; ++tries)
                    tap(page === 2 && board.keysPage === 1 ? "more" : "page")
                if (page === 0 && (c !== small) !== (board.shift > 0))
                    tap("shift")
                tap(small)
            }
        }

        function chipTexts() {
            return board.chips.map(function(chip) { return chip.text })
        }

        function test_every_character_can_be_typed_data() {
            return [{ tag: "square", round: false }, { tag: "round", round: true }]
        }

        function test_every_character_can_be_typed(data) {
            open(data.round, { mode: "password", maxLength: 200 })
            var all = ""
            for (var code = 32; code < 127; ++code)
                all += String.fromCharCode(code)
            typeText(all)
            compare(board.text, all)
            compare(chipTexts().length, 0)
        }

        // Keys leave no gap between them, are on the screen and not too small.
        function test_keys_cover_the_keyboard_data() {
            var rows = []
            var modes = ["text", "search", "password", "digits"]
            for (var i = 0; i < 8; ++i)
                rows.push({ tag: modes[i % 4] + (i < 4 ? " square" : " round"),
                            mode: modes[i % 4], round: i >= 4 })
            return rows
        }

        function test_keys_cover_the_keyboard(data) {
            open(data.round, { mode: data.mode })
            for (var page = 0; page < (data.mode === "digits" ? 1 : 3); ++page) {
                board.keysPage = page
                var keys = board.keys
                for (var i = 0; i < keys.length; ++i) {
                    verify(keys[i].pitch >= 28 && keys[i].h >= 36, keys[i].id)
                    compare(board.keyAt(keys[i].middle, keys[i].centre), i)
                    var last = i + 1 === keys.length || keys[i + 1].y !== keys[i].y
                    compare(keys[i].x + keys[i].w, last ? board.width : keys[i + 1].x)
                    var x = keys[i].middle - board.width / 2
                    var y = keys[i].centre - board.height / 2
                    verify(!data.round || Math.sqrt(x * x + y * y) < 172, keys[i].id)
                }
                compare(keys[keys.length - 1].y + keys[keys.length - 1].h, board.height)
            }
        }

        function test_sentences_start_with_a_capital() {
            open(false)
            compare(board.shift, 1)
            typeText("Hi")
            tap("space")
            tap("space")
            compare(board.text, "Hi ")
            tap("a")
            compare(board.text, "Hi a")
            typeText(". ")
            compare(board.keysPage, 0)
            compare(board.shift, 1)
        }

        function test_two_taps_on_shift_keep_the_capitals() {
            open(false, {}, "x")
            tap("shift")
            tap("shift")
            compare(board.shift, 2)
            tap("a")
            tap("b")
            tap("shift")
            tap("c")
            compare(board.text, "xABc")
        }

        // The key under the lifting finger counts, and is shown above it.
        function test_slide_to_another_key() {
            open(false, {}, "x")
            var from = key("q")
            var to = key("o")
            mousePress(board, from.x + 5, from.y + 10)
            var bubble = findChild(board, "keyboardBubble")
            verify(bubble.visible)
            mouseMove(board, to.x + 10, to.y + 10)
            verify(bubble.visible && bubble.y + bubble.height <= to.y)
            wait(420)
            mouseRelease(board, to.x + 10, to.y + 10)
            compare(board.text, "xo")
            verify(!bubble.visible)
        }

        // A finger that slips off Done or the backspace does nothing.
        function test_leaving_a_button_does_nothing() {
            open(false, {}, "abc")
            var bar = board.layout.bar
            mousePress(board, board.width - 20, bar.y + 10)
            mouseMove(board, board.width - 20, board.layout.keysTop + 60)
            wait(420)
            mouseRelease(board, board.width - 20, board.layout.keysTop + 60)
            compare(accepted.count, 0)
            compare(board.text, "abc")
        }

        function test_caret_and_backspace() {
            open(false, { mode: "password" }, "abcd")
            var line = board.layout.line
            mousePress(board, line.x + 1, line.y + 20)
            mouseRelease(board, line.x + 1, line.y + 20)
            compare(board.cursor, 0)
            tap("x")
            tap("y")
            compare(board.text, "xyabcd")
            compare(board.cursor, 2)
            tapPart("back")
            compare(board.text, "xabcd")
            board.cursor = 5
            var back = board.layout.back
            mousePress(board, back.x + 10, back.y + 10)
            tryCompare(board, "text", "", 2000)
            mouseRelease(board, back.x + 10, back.y + 10)
            compare(findChild(board, "keyboardRepeat").running, false)
        }

        function test_long_text_keeps_the_caret_in_sight() {
            open(false, { mode: "password", maxLength: 40 })
            for (var i = 0; i < 45; ++i)
                tap("m")
            compare(board.text.length, 40)
            var caret = findChild(board, "keyboardCaret")
            verify(caret.x > 0 && caret.x + caret.width <= caret.parent.width, caret.x)
        }

        function test_cancel_done_and_swipe() {
            open(false, { canAccept: false }, "abc")
            tapPart("done")
            compare(accepted.count, 0)
            board.canAccept = true
            tapPart("done")
            compare(accepted.count, 1)
            tapPart("cancel")
            compare(cancelled.count, 1)
            mousePress(board, 10, 250)
            mouseMove(board, 120, 255)
            mouseMove(board, 260, 260)
            mouseRelease(board, 260, 260)
            compare(cancelled.count, 2)
            compare(board.text, "abc")
        }

        function swipeDown(x, from) {
            mousePress(board, x, from)
            mouseMove(board, x + 5, from + 80)
            mouseMove(board, x + 10, from + 170)
            mouseRelease(board, x + 10, from + 170)
        }

        function test_swipe_down_data() {
            return [
                { tag: "text, from the line", mode: "text", from: 70, hides: 1 },
                { tag: "search, from a key", mode: "search", from: 150, hides: 1 },
                { tag: "password", mode: "password", from: 150, hides: 0 },
                { tag: "digits", mode: "digits", from: 150, hides: 0 }
            ]
        }

        function test_swipe_down(data) {
            open(false, { mode: data.mode }, "12")
            swipeDown(60, data.from)
            compare(accepted.count, data.hides)
            compare(cancelled.count, 0)
            if (!data.hides)
                return
            compare(board.text, "12")
            board.canAccept = false
            swipeDown(60, data.from)
            compare(accepted.count, 1)
            compare(board.text, "12")
        }

        function test_words_are_offered() {
            open(false)
            tryVerify(function() {
                board.begin("I have a dentis")
                return chipTexts()[0] === "dentist"
            })
            tapPart("chip0")
            compare(board.text, "I have a dentist ")
            typeText(".")
            compare(board.text, "I have a dentist.")
            board.begin("Mond")
            compare(chipTexts()[0], "Monday")
            board.begin("im")
            compare(chipTexts()[0], "I'm")
            board.begin("dont")
            compare(chipTexts()[0], "don't")
            board.begin("wit")
            compare(chipTexts()[0], "with")
            board.begin("meeting")
            verify(chipTexts().indexOf("meetings") < 0)
            board.begin("Coktail")
            compare(chipTexts()[0], "Cocktail")
            board.begin("meetimg")
            compare(chipTexts()[0], "meeting")
            board.begin("DENTI")
            compare(chipTexts()[0], "DENTIST")
            board.begin("meeting now")
            board.cursor = 3
            compare(chipTexts().length, 0)
        }

        function test_phrases_come_first() {
            open(false, { phrases: ["Meeting", "Day off", "Dentist"] })
            compare(chipTexts(), ["Meeting", "Day off"])
            tap("d")
            compare(chipTexts()[0], "Day off")
            tap("e")
            compare(chipTexts()[0], "Dentist")
            tapPart("chip0")
            compare(board.text, "Dentist")
        }

        function test_search_offers_the_choices() {
            open(true, { mode: "search" })
            compare(chipTexts().length, 0)
            board.choices = [{ text: "Seattle", detail: "Washington" },
                             { text: "Seaton", detail: "England" },
                             { text: "Seaham", detail: "England" }]
            compare(chipTexts(), ["Seattle", "Seaton"])
            tapPart("chip1")
            compare(chosen.count, 1)
            compare(chosen.signalArguments[0][0], 1)
            compare(board.text, "")
            compare(findChild(board, "keyboard_done").text, "See all")
            board.choices = board.choices.slice(0, 2)
            compare(findChild(board, "keyboard_done").text, "Done")
        }

        // ---- Speaking ----

        function voice() { return findChild(board, "keyboardVoice") }

        // Presses the microphone key, speaks PHRASE and returns to the keys.
        function say(phrase) {
            tap("voice")
            var client = voice().client
            compare(client.phase, "starting")
            client.phase = "listening"
            client.answer(phrase)
            tryVerify(function() { return !voice() })
        }

        function test_speech_goes_where_the_caret_is() {
            open(false)
            tryVerify(function() {
                board.begin("dentis")
                return chipTexts()[0] === "dentist"
            })
            board.begin("")
            say("Pick up the kids.")
            compare(board.text, "Pick up the kids ")
            compare(board.cursor, board.text.length)
            say("And the dog.")
            compare(board.text, "Pick up the kids and the dog ")
            say("Monday.")
            compare(board.text, "Pick up the kids and the dog Monday ")
            tap("s")
            compare(board.text, "Pick up the kids and the dog Monday s")
            board.erase()
            board.cursor = 12
            say("I think.")
            compare(board.text, "Pick up the I think kids and the dog Monday ")
            board.begin("Done. ")
            say("Call her. She waits.")
            compare(board.text, "Done. Call her. She waits. ")
            board.type({ kind: "char", id: "!", label: "!" })
            compare(board.text, "Done. Call her. She waits.!")
        }

        function test_a_search_can_be_spoken() {
            open(true, { mode: "search" }, "Lon")
            say("Portland, Oregon.")
            compare(board.text, "Portland, Oregon")
            compare(accepted.count, 0)
            // What is found is shown without another tap.
            board.choices = [{ text: "Portland", detail: "Oregon" }]
            say("Portland.")
            compare(board.text, "Portland")
            compare(accepted.count, 1)
        }

        function test_swipe_down_stops_speaking() {
            open(false, {}, "Buy")
            tap("voice")
            swipeDown(160, 150)
            tryVerify(function() { return !voice() })
            compare(accepted.count, 0)
            compare(board.text, "Buy")
        }

        function test_speaking_step_by_step() {
            open(false, {}, "Buy")
            tap("voice")
            var client = voice().client
            var title = findChild(board, "keyboardVoiceTitle")
            var microphone = findChild(board, "keyboardVoiceMicrophone")
            compare(title.text, "Getting ready")
            verify(!microphone.visible)
            verify(!findChild(board, "keyboard_done").visible)
            // Too early to be done.
            tapAt(160, 250)
            compare(client.phase, "starting")
            client.phase = "listening"
            compare(title.text, "Speak now")
            verify(microphone.visible)
            tapAt(160, 250)
            compare(client.phase, "working")
            compare(title.text, "Writing")
            client.answer("")
            compare(title.text, "I didn't hear anything")
            tapAt(160, 250)
            compare(client.phase, "starting")
            compare(board.text, "Buy")
        }

        // Cancel and the swipe lead back to the keys, not out of the keyboard.
        function test_cancel_speaking() {
            open(false, {}, "Buy")
            tap("voice")
            tapPart("cancel")
            tryVerify(function() { return !voice() })
            tap("voice")
            mousePress(board, 10, 250)
            mouseMove(board, 120, 255)
            mouseMove(board, 260, 260)
            mouseRelease(board, 260, 260)
            tryVerify(function() { return !voice() })
            compare(cancelled.count, 0)
            tap("voice")
            voice().client.failed("interrupted")
            tryVerify(function() { return !voice() })
            compare(board.text, "Buy")
            tap("s")
            compare(board.text, "Buys")
        }

        function test_no_microphone_key_data() {
            return [{ tag: "password", mode: "password", installed: true },
                    { tag: "digits", mode: "digits", installed: true },
                    { tag: "not installed", mode: "text", installed: false }]
        }

        function test_no_microphone_key(data) {
            var maker = KeyboardState.dictation()
            if (!data.installed)
                KeyboardState.found.dictation = null
            open(false, { mode: data.mode })
            compare(findChild(board, "key_voice"), null)
            KeyboardState.found.dictation = maker
        }

        // The edge swipes are off for as long as a keyboard is on the screen.
        function test_state() {
            compare(KeyboardState.open, false)
            open(false)
            compare(KeyboardState.open, true)
            board.visible = false
            compare(KeyboardState.open, false)
            board.visible = true
            compare(KeyboardState.open, true)
        }
    }
}
