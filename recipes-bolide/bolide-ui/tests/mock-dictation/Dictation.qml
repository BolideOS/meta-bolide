import QtQuick 2.12

// Stands in for the client of bolide-dictation; the test plays the service.
Item {
    property string phase: "idle"
    property real loudness: 0

    signal heard(string text)
    signal failed(string reason)

    function start() { phase = "starting" }
    function finish() { phase = "working" }

    function answer(text) {
        phase = "idle"
        if (text)
            heard(text)
        else
            failed("nothing-heard")
    }
}
