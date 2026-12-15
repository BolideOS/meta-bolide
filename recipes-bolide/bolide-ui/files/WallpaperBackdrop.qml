import QtQuick 2.12
import Nemo.Configuration 1.0

// Full-screen backdrop that shows the user's wallpaper, softened and darkened
// so text stays legible. Apps that would otherwise draw their own mesh use it
// to match the rest of the OS.
//
// The soft look costs nothing at run time: the image is decoded at a tiny
// size and the GPU's bilinear filter stretches it back up, so there is no
// blur shader and no offscreen pass. Decoding a few dozen pixels is also
// cheaper than decoding the full wallpaper, and it runs off the GUI thread.
Item {
    id: root

    readonly property string defaultSource:
        "file:///usr/share/bolide-shell/wallpapers/full/000-flatmesh.jpg"

    property real scrimOpacity: 0.65
    property int softWidth: 48
    readonly property string configuredSource: String(setting.value || "")
    readonly property string solidColor: solidColorOf(configuredSource)
    readonly property string imageSource: imageSourceOf(configuredSource)

    function solidColorOf(value) {
        var match = /^solid:(#[0-9a-fA-F]{6})$/.exec(String(value || ""))
        return match ? match[1] : ""
    }

    // Animated wallpapers ship a still image next to the QML file; a still is
    // all this backdrop may draw.
    function imageSourceOf(value) {
        var source = String(value || "")
        if (solidColorOf(source) !== "")
            return ""
        if (source.length === 0)
            return defaultSource
        return source.replace(/\.qml$/i, ".jpg")
    }

    ConfigurationValue {
        id: setting
        key: "/desktop/bolide/background-filename"
        defaultValue: ""
    }

    Rectangle {
        objectName: "backdropBase"
        anchors.fill: parent
        color: root.solidColor !== "" ? root.solidColor : "black"
    }

    Image {
        id: wallpaper
        objectName: "backdropImage"
        anchors.fill: parent
        visible: status === Image.Ready
        source: root.imageSource
        sourceSize.width: root.softWidth
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        cache: true
    }

    Rectangle {
        objectName: "backdropScrim"
        anchors.fill: parent
        color: "black"
        opacity: root.scrimOpacity
        visible: root.solidColor === ""
    }
}
