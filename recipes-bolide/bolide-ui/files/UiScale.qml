pragma Singleton

import QtQuick 2.12
import Nemo.Configuration 1.0

QtObject {
    id: root

    property string textSize: "standard"
    property string controlSize: "standard"
    property string fontFamily: ""
    property bool initialized: false

    function normalizeSize(value) {
        var normalized = String(value === undefined ? "" : value)
            .trim().toLowerCase()
        return normalized === "large" || normalized === "extra-large"
            ? normalized : "standard"
    }

    function normalizeFont(value) {
        return value === undefined || value === null ? "" : String(value).trim()
    }

    function numericBase(basePx) {
        var value = Number(basePx)
        return isFinite(value) && value > 0 ? value : 0
    }

    function textPx(basePx) {
        var base = numericBase(basePx)
        if (base === 0)
            return 0
        if (textSize === "large")
            return base * 1.25
        if (textSize === "extra-large")
            return base * 1.5
        return base
    }

    function controlPx(basePx) {
        var base = numericBase(basePx)
        if (base === 0)
            return 0
        var minimum = 44
        if (controlSize === "large")
            minimum = 52
        else if (controlSize === "extra-large")
            minimum = 60
        return Math.max(base, minimum)
    }

    function syncTextSize() {
        var normalized = normalizeSize(textSize)
        if (textSize !== normalized) {
            textSize = normalized
            return
        }
        if (textSizeSetting.value !== normalized)
            textSizeSetting.value = normalized
    }

    function syncControlSize() {
        var normalized = normalizeSize(controlSize)
        if (controlSize !== normalized) {
            controlSize = normalized
            return
        }
        if (controlSizeSetting.value !== normalized)
            controlSizeSetting.value = normalized
    }

    function syncFontFamily() {
        var normalized = normalizeFont(fontFamily)
        if (fontFamily !== normalized) {
            fontFamily = normalized
            return
        }
        if (fontFamilySetting.value !== normalized)
            fontFamilySetting.value = normalized
    }

    onTextSizeChanged: if (initialized) syncTextSize()
    onControlSizeChanged: if (initialized) syncControlSize()
    onFontFamilyChanged: if (initialized) syncFontFamily()

    property var textSizeSetting: ConfigurationValue {
        key: "/org/bolideos/settings/text-size"
        defaultValue: "standard"
        onValueChanged: if (root.initialized)
            root.textSize = root.normalizeSize(value)
    }

    property var controlSizeSetting: ConfigurationValue {
        key: "/org/bolideos/settings/control-size"
        defaultValue: "standard"
        onValueChanged: if (root.initialized)
            root.controlSize = root.normalizeSize(value)
    }

    property var fontFamilySetting: ConfigurationValue {
        key: "/org/bolideos/settings/font-family"
        defaultValue: ""
        onValueChanged: if (root.initialized)
            root.fontFamily = root.normalizeFont(value)
    }

    Component.onCompleted: {
        textSize = normalizeSize(textSizeSetting.value)
        controlSize = normalizeSize(controlSizeSetting.value)
        fontFamily = normalizeFont(fontFamilySetting.value)
        initialized = true
        syncTextSize()
        syncControlSize()
        syncFontFamily()
    }
}

