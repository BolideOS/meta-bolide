import QtQuick 2.9
import Nemo.DBus 2.0

/*
 * Speech to text for the shared keyboard (org.bolide.ui). Creating
 * this starts the service, so create it when the microphone is wanted and
 * destroy it afterwards.
 *
 *   start()    listen to one phrase
 *   finish()   enough said, write it down
 *   cancel()   forget it
 *
 * phase goes "starting", "listening", "working" and back to "idle"; then
 * either heard(text) or failed(reason) was emitted, except after cancel().
 * The reason is "nothing-heard", "interrupted" when the screen went off, or
 * one of the microphone's and the model's.
 */
Item {
    id: dictation

    property string phase: "idle"
    // How loud the voice is, 0 to 1.
    property real loudness: 0

    signal heard(string text)
    signal failed(string reason)

    function start() {
        loudness = 0
        phase = "starting"
        service.typedCall("Start", [], undefined, function() { done("no-audio") })
    }

    function finish() {
        if (phase === "listening")
            service.typedCall("Finish", [])
    }

    function cancel() {
        if (phase === "idle")
            return
        phase = "idle"
        service.typedCall("Cancel", [])
    }

    function done(reason) {
        if (phase === "idle")
            return
        phase = "idle"
        failed(reason)
    }

    Component.onDestruction: cancel()

    // The service always answers, unless it crashed.
    Timer {
        id: silence
        interval: dictation.phase === "listening" ? 5000 : 30000
        running: dictation.phase !== "idle"
        onTriggered: dictation.done("no-audio")
    }

    DBusInterface {
        id: service

        bus: DBus.SessionBus
        service: "org.bolideos.Dictation"
        path: "/org/bolideos/Dictation"
        iface: "org.bolideos.Dictation"
        signalsEnabled: true

        function state(name) {
            if (dictation.phase !== "idle" && name !== "idle")
                dictation.phase = name
        }

        function level(percent) {
            if (dictation.phase === "starting")
                dictation.phase = "listening"
            dictation.loudness = percent / 100
            silence.restart()
        }

        function result(text) {
            // While starting it can only be a late answer to a cancelled phrase.
            if (dictation.phase !== "listening" && dictation.phase !== "working")
                return
            dictation.phase = "idle"
            dictation.heard(text)
        }

        function failed(reason) {
            dictation.done(reason)
        }
    }
}
