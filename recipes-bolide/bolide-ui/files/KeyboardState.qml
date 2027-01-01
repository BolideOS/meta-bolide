pragma Singleton

import QtQml 2.12

// Whether a keyboard is on the screen. Its keys reach up to the edges, so the
// shell and the apps leave the edge swipes alone for as long as it is:
//   Application { overridesSystemGestures: KeyboardState.open }
QtObject {
    property var board: null
    readonly property bool open: board !== null

    readonly property var found: ({})
    // Makes a `Dictation` (bolide-dictation), or null on a watch without it.
    function dictation() {
        if (found.dictation === undefined) {
            var maker = Qt.createComponent("../dictation/Dictation.qml")
            found.dictation = maker.status === Component.Ready ? maker : null
        }
        return found.dictation
    }
}
