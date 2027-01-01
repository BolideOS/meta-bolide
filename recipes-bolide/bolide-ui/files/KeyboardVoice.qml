import QtQuick 2.12
import org.bolide.ui 1.0

// What the keyboard shows in place of its keys while it is spoken to. The
// keyboard passes the touches on: tap().
Rectangle {
    id: voice

    objectName: "keyboardVoice"

    property var keyboard
    // Exists for as long as this does: it starts the speech service.
    property var client: null
    readonly property string phase: client ? client.phase : "idle"
    readonly property bool listening: phase === "listening"
    readonly property bool waiting: phase === "starting" || phase === "working"
    property string problem: ""

    signal said(string phrase)
    signal closed()

    color: "black"

    Component.onCompleted: {
        client = KeyboardState.dictation().createObject(voice)
        client.start()
    }

    function tap() {
        if (listening)
            client.finish()
        else if (phase === "idle")
            client.start()
    }

    Connections {
        target: voice.client
        function onHeard(text) { voice.said(text) }
        function onFailed(reason) {
            voice.problem = reason === "nothing-heard"
                ? "I didn't hear anything" : "The microphone isn't available"
            // The screen went off.
            if (reason === "interrupted")
                voice.closed()
        }
    }

    Item {
        id: middle

        readonly property real size: Math.round(Math.min(voice.width,
                                                         voice.height) * 0.4)

        x: voice.width / 2
        y: voice.height * 0.38

        // As large as the voice is loud.
        Rectangle {
            objectName: "keyboardVoiceRing"
            anchors.centerIn: parent
            visible: voice.listening
            width: middle.size
            height: width
            radius: width / 2
            color: voice.keyboard.accent
            opacity: 0.35
            scale: 1 + 0.6 * (voice.client ? voice.client.loudness : 0)
            Behavior on scale { NumberAnimation { duration: 90 } }
        }
        Rectangle {
            anchors.centerIn: parent
            width: middle.size
            height: width
            radius: width / 2
            color: voice.listening ? voice.keyboard.accent : voice.keyboard.chipColor
        }
        Image {
            objectName: "keyboardVoiceMicrophone"
            anchors.centerIn: parent
            visible: !voice.waiting
            width: Math.round(middle.size * 0.56)
            height: width
            sourceSize: Qt.size(width, height)
            source: "keyboard-microphone.svg"
            opacity: voice.listening ? 1 : 0.6
        }
        Row {
            anchors.centerIn: parent
            visible: voice.waiting
            spacing: middle.size * 0.09

            Repeater {
                model: 3
                Rectangle {
                    width: middle.size * 0.13
                    height: width
                    radius: width / 2
                    color: voice.keyboard.textColor
                    opacity: index === steps.step ? 1 : 0.35
                }
            }
        }
    }

    // A few steps a second: writing needs the processor for itself.
    Timer {
        id: steps
        property int step: 0
        interval: 350
        repeat: true
        running: voice.waiting
        onTriggered: step = (step + 1) % 3
    }

    Text {
        id: title
        objectName: "keyboardVoiceTitle"
        anchors.horizontalCenter: parent.horizontalCenter
        y: voice.height * 0.7
        width: voice.width * 0.8
        height: voice.height * 0.13
        text: voice.phase === "starting" ? "Getting ready"
            : voice.phase === "working" ? "Writing"
            : voice.listening ? "Speak now" : voice.problem
        color: voice.keyboard.textColor
        font.family: voice.keyboard.fontFamily
        font.pixelSize: height * 0.82
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: height * 0.5
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    Text {
        objectName: "keyboardVoiceHint"
        anchors.horizontalCenter: parent.horizontalCenter
        y: voice.height * 0.83
        width: voice.width * 0.6
        height: voice.height * 0.1
        visible: !voice.waiting
        text: voice.listening ? "Tap when done" : "Tap to try again"
        color: voice.keyboard.dimColor
        font.family: title.font.family
        font.pixelSize: height * 0.8
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: height * 0.5
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
