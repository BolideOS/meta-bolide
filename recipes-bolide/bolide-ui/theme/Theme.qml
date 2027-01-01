/*
 * Theme.qml: the colours, fonts and gradients of the chosen theme, for the
 * shell, its settings and every app.
 *
 * Follows the theme picked in Settings by itself, also while an app is open.
 * Canvas-side colours are strings (rgba format) for the JS context, the
 * others are colours (#AARRGGBB).
 *
 * Policy: text colours are never fully transparent, for legibility. Use
 * AppColors for opaque ones.
 */

pragma Singleton

import QtQuick 2.12
import Nemo.Configuration 1.0
import org.bolide.ui 1.0

QtObject {
    id: theme

    // Increments on theme change — Canvas watches this to trigger repaint
    property int version: 0

    // Current theme identifier
    property string currentTheme

    // Available theme keys
    readonly property var themeNames: ["classic", "deepBlue", "ember", "arctic",
                                      "neon", "graphite", "aurora"]

    // ================================================================
    // STATIC: FONTS (same across all themes)
    // ================================================================
    readonly property string fontFamily:
        UiScale.fontFamily || "Roboto Condensed"
    readonly property real letterSpacing: -0.5

    // H1: Large display numbers (battery %, big stats)
    readonly property real h1Size: 8
    readonly property int h1Weight: 63

    // H2: Section headers, graph titles, selected items
    readonly property real h2Size: 7
    readonly property int h2Weight: 70

    // H3: Regular body text, unselected menu items
    readonly property real h3Size: 5
    readonly property int h3Weight: 52

    // Caption: Small labels, axis labels
    readonly property real captionSize: 4
    readonly property int captionWeight: 25

    // Menu item label size (Dims.l units)
    readonly property real menuFontSize: 9

    // Menu font weights
    readonly property int menuSelectedWeight: 70
    readonly property int menuUnselectedWeight: 52

    // Graph title sizing
    readonly property real graphTitleSizeFactor: 0.22
    readonly property int graphTitleWeight: 50

    // ================================================================
    // DYNAMIC: set from the table of the current theme
    // ================================================================

    // --- App Background ---
    property color appCenterColor
    property color appOuterColor

    // --- Text Colors (never fully transparent) ---
    property color textPrimary
    property color textSecondary
    property color textDisabled
    property color textAccent

    // --- Menu Highlight Gradient ---
    property color menuHighlightColor
    property real menuHighlightHold
    property string menuHighlightStyle   // "classic" = flat, "separator" = Garmin-style, "rounded" = pill-border
    property color menuSelectedText
    property color menuUnselectedText

    // --- Menu Border Gradient ---
    property color menuBorderColor
    property real menuBorderHold

    // --- Rounded highlight (used when menuHighlightStyle === "rounded") ---
    property int menuRoundedRadius
    property int menuRoundedBorderWidth
    property color menuRoundedBorderColor

    // --- Separator Line ---
    property color separatorActive
    property color separatorInactive

    // --- Icons ---
    property color iconActive
    property color iconInactive
    property color iconDisabled

    // --- Buttons ---
    property color buttonActiveBackground
    property color buttonActiveForeground
    property color buttonInactiveBackground
    property color buttonInactiveForeground

    // --- Slider fill ---
    property color sliderFillColor

    // --- Surfaces (panel/card backgrounds) ---
    property color surfaceColor
    property color surfaceDimColor
    property real cardGradientOpacity

    // --- Graph: QML-side (color type, hex) ---
    property color graphBorderColor

    // --- Graph: Canvas-side (string type, rgba for JS context) ---
    // Opacities tuned for AMOLED (true black background needs stronger colors)
    property string graphLineColor
    property string graphFillTop
    property real graphFillHold
    property string graphFillMid
    property string graphFillBottom
    property string graphGrid
    property string graphGlow
    property string graphTitleFill
    property string graphXAxisLabel
    property string graphYAxisLabel
    property string graphChargingTop
    property string graphChargingMid
    property string graphChargingBottom
    property string graphNowLine
    property string graphNowText
    property string graphDayLabel

    // --- Graded intensity colors ---
    // Use these when a value maps to a low→medium→high scale,
    // e.g. power consumption, signal strength, sensor activity.
    // gradeLow = eco / minimal, gradeMid = moderate, gradeHigh = heavy / maximum.
    property color gradeLow
    property color gradeMid
    property color gradeHigh

    // --- Health Status Colors ---
    property color healthGood
    property color healthOk
    property color healthWarn
    property color healthBad

    // ================================================================
    // THEME DEFINITIONS
    // ================================================================
    readonly property var _themes: ({
        "classic": {
            "appCenterColor": "#000000",
            "appOuterColor": "#000000",
            "menuHighlightStyle": "classic",
            "menuRoundedRadius": 0,
            "menuRoundedBorderWidth": 0,
            "menuRoundedBorderColor": "transparent",
            "textPrimary": "#FFFFFF",
            "textSecondary": "#AAFFFFFF",
            "textDisabled": "#55FFFFFF",
            "textAccent": "#FFFFFF",
            "menuHighlightColor": "#44FFFFFF",
            "menuHighlightHold": 0.3,
            "menuSelectedText": "#FFFFFF",
            "menuUnselectedText": "#AAFFFFFF",
            "menuBorderColor": "#44FFFFFF",
            "menuBorderHold": 0.3,
            "separatorActive": "#FFFFFF",
            "separatorInactive": "#55FFFFFF",
            "iconActive": "#FFFFFF",
            "iconInactive": "#88FFFFFF",
            "iconDisabled": "#44FFFFFF",
            "buttonActiveBackground": "#44FFFFFF",
            "buttonActiveForeground": "#FFFFFF",
            "buttonInactiveBackground": "#22FFFFFF",
            "buttonInactiveForeground": "#AAFFFFFF",
            "sliderFillColor": "#FFFFFF",
            "surfaceColor": "#222222",
            "surfaceDimColor": "#111111",
            "cardGradientOpacity": 0.0,
            "graphBorderColor": "#66FFFFFF",
            "graphLineColor": "#FFFFFF",
            "graphFillTop": "rgba(255,255,255,0.60)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(255,255,255,0.25)",
            "graphFillBottom": "rgba(255,255,255,0.05)",
            "graphGrid": "rgba(255,255,255,0.35)",
            "graphGlow": "rgba(255,255,255,0.40)",
            "graphTitleFill": "rgba(255,255,255,1.0)",
            "graphXAxisLabel": "rgba(255,255,255,0.80)",
            "graphYAxisLabel": "rgba(255,255,255,0.80)",
            "graphChargingTop": "rgba(255,255,255,0.60)",
            "graphChargingMid": "rgba(255,255,255,0.25)",
            "graphChargingBottom": "rgba(255,255,255,0.05)",
            "graphNowLine": "rgba(255,255,255,0.70)",
            "graphNowText": "rgba(255,255,255,0.90)",
            "graphDayLabel": "rgba(255,255,255,0.75)",
            "gradeLow": "#00E676",
            "gradeMid": "#FFEA00",
            "gradeHigh": "#FF1744",
            "healthGood": "#4CAF50",
            "healthOk": "#FF9800",
            "healthWarn": "#FF5722",
            "healthBad": "#F44336"
        },
        "deepBlue": {
            "appCenterColor": "#0044A6",
            "menuHighlightStyle": "separator",
            "menuRoundedRadius": 0,
            "menuRoundedBorderWidth": 0,
            "menuRoundedBorderColor": "transparent",
            "appOuterColor": "#00010C",
            "textPrimary": "#FFFFFF",
            "textSecondary": "#B3FFFFFF",
            "textDisabled": "#59FFFFFF",
            "textAccent": "#FFD700",
            "menuHighlightColor": "#CC1785DD",
            "menuHighlightHold": 0.3,
            "menuSelectedText": "#FFFFFF",
            "menuUnselectedText": "#FFFFFF",
            "menuBorderColor": "#88FFFFFF",
            "menuBorderHold": 0.3,
            "separatorActive": "#FFFFFF",
            "separatorInactive": "#DDFFFFFF",
            "iconActive": "#FFD700",
            "iconInactive": "#88FFFFFF",
            "iconDisabled": "#44FFFFFF",
            "buttonActiveBackground": "#CC1785DD",
            "buttonActiveForeground": "#FFFFFF",
            "buttonInactiveBackground": "#33FFFFFF",
            "buttonInactiveForeground": "#AAFFFFFF",
            "sliderFillColor": "#00BFA5",
            "surfaceColor": "#333333",
            "surfaceDimColor": "#222222",
            "cardGradientOpacity": 0.90,
            "graphBorderColor": "#8850C0FF",
            "graphLineColor": "#FFB74D",
            "graphFillTop": "rgba(255,152,0,0.85)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(255,152,0,0.40)",
            "graphFillBottom": "rgba(255,152,0,0.05)",
            "graphGrid": "rgba(80,160,255,0.50)",
            "graphGlow": "rgba(255,180,60,0.60)",
            "graphTitleFill": "rgba(100,200,255,1.0)",
            "graphXAxisLabel": "rgba(255,200,100,0.85)",
            "graphYAxisLabel": "rgba(160,220,255,0.85)",
            "graphChargingTop": "rgba(76,175,80,0.75)",
            "graphChargingMid": "rgba(76,175,80,0.35)",
            "graphChargingBottom": "rgba(76,175,80,0.05)",
            "graphNowLine": "rgba(0,220,255,0.70)",
            "graphNowText": "rgba(0,220,255,0.90)",
            "graphDayLabel": "rgba(255,255,255,0.75)",
            "gradeLow": "#00E676",
            "gradeMid": "#FFEA00",
            "gradeHigh": "#FF1744",
            "healthGood": "#4CAF50",
            "healthOk": "#FF9800",
            "healthWarn": "#FF5722",
            "healthBad": "#F44336"
        },
        "ember": {
            "appCenterColor": "#3E1800",
            "menuHighlightStyle": "separator",
            "menuRoundedRadius": 0,
            "menuRoundedBorderWidth": 0,
            "menuRoundedBorderColor": "transparent",
            "appOuterColor": "#0A0000",
            "textPrimary": "#FFF3E0",
            "textSecondary": "#B3FFF3E0",
            "textDisabled": "#59FFF3E0",
            "textAccent": "#FF8A65",
            "menuHighlightColor": "#CCFF6D00",
            "menuHighlightHold": 0.3,
            "menuSelectedText": "#FFF3E0",
            "menuUnselectedText": "#FFF3E0",
            "menuBorderColor": "#88FFB74D",
            "menuBorderHold": 0.3,
            "separatorActive": "#FFF3E0",
            "separatorInactive": "#DDFFF3E0",
            "iconActive": "#FF8A65",
            "iconInactive": "#88FFCCBC",
            "iconDisabled": "#44FFCCBC",
            "buttonActiveBackground": "#CCFF6D00",
            "buttonActiveForeground": "#1A0A00",
            "buttonInactiveBackground": "#33FFF3E0",
            "buttonInactiveForeground": "#AAFFF3E0",
            "sliderFillColor": "#FFD740",
            "surfaceColor": "#3D2B1F",
            "surfaceDimColor": "#2B1B11",
            "cardGradientOpacity": 0.90,
            "graphBorderColor": "#88FF8A00",
            "graphLineColor": "#00E5FF",
            "graphFillTop": "rgba(0,229,255,0.80)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(0,229,255,0.40)",
            "graphFillBottom": "rgba(0,229,255,0.05)",
            "graphGrid": "rgba(0,229,255,0.40)",
            "graphGlow": "rgba(0,229,255,0.55)",
            "graphTitleFill": "rgba(255,200,100,1.0)",
            "graphXAxisLabel": "rgba(255,180,80,0.85)",
            "graphYAxisLabel": "rgba(100,220,255,0.85)",
            "graphChargingTop": "rgba(76,175,80,0.75)",
            "graphChargingMid": "rgba(76,175,80,0.35)",
            "graphChargingBottom": "rgba(76,175,80,0.05)",
            "graphNowLine": "rgba(255,180,60,0.70)",
            "graphNowText": "rgba(255,180,60,0.90)",
            "graphDayLabel": "rgba(255,243,224,0.75)",
            "gradeLow": "#00E676",
            "gradeMid": "#FFEA00",
            "gradeHigh": "#FF1744",
            "healthGood": "#4CAF50",
            "healthOk": "#FF9800",
            "healthWarn": "#FF5722",
            "healthBad": "#F44336"
        },
        "arctic": {
            "appCenterColor": "#004D54",
            "appOuterColor": "#00090A",
            "menuHighlightStyle": "rounded",
            "menuRoundedRadius": 12,
            "menuRoundedBorderWidth": 2,
            "menuRoundedBorderColor": "#00E676",
            "textPrimary": "#E0F7FA",
            "textSecondary": "#B3E0F7FA",
            "textDisabled": "#59E0F7FA",
            "textAccent": "#00E5FF",
            "menuHighlightColor": "#CC00BCD4",
            "menuHighlightHold": 0.4,
            "menuSelectedText": "#FFFFFF",
            "menuUnselectedText": "#E0F7FA",
            "menuBorderColor": "#8800E676",
            "menuBorderHold": 0.3,
            "separatorActive": "#00E5FF",
            "separatorInactive": "#4400BCD4",
            "iconActive": "#00E5FF",
            "iconInactive": "#8800BCD4",
            "iconDisabled": "#4400BCD4",
            "buttonActiveBackground": "#CC00BCD4",
            "buttonActiveForeground": "#00191C",
            "buttonInactiveBackground": "#33E0F7FA",
            "buttonInactiveForeground": "#AAE0F7FA",
            "sliderFillColor": "#00E5FF",
            "surfaceColor": "#1A3A3A",
            "surfaceDimColor": "#0D2626",
            "cardGradientOpacity": 0.90,
            "graphBorderColor": "#8800BCD4",
            "graphLineColor": "#00E5FF",
            "graphFillTop": "rgba(0,229,255,0.85)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(0,229,255,0.40)",
            "graphFillBottom": "rgba(0,229,255,0.05)",
            "graphGrid": "rgba(0,188,212,0.45)",
            "graphGlow": "rgba(0,229,255,0.55)",
            "graphTitleFill": "rgba(0,229,255,1.0)",
            "graphXAxisLabel": "rgba(0,229,255,0.85)",
            "graphYAxisLabel": "rgba(0,229,255,0.85)",
            "graphChargingTop": "rgba(0,230,118,0.75)",
            "graphChargingMid": "rgba(0,230,118,0.35)",
            "graphChargingBottom": "rgba(0,230,118,0.05)",
            "graphNowLine": "rgba(255,255,255,0.70)",
            "graphNowText": "rgba(255,255,255,0.90)",
            "graphDayLabel": "rgba(224,247,250,0.75)",
            "gradeLow": "#00E676",
            "gradeMid": "#FFEA00",
            "gradeHigh": "#FF1744",
            "healthGood": "#00E676",
            "healthOk": "#FFD600",
            "healthWarn": "#FF6E40",
            "healthBad": "#FF1744"
        },
        "neon": {
            "appCenterColor": "#34104F",
            "appOuterColor": "#07010F",
            "menuHighlightStyle": "rounded",
            "menuRoundedRadius": 18,
            "menuRoundedBorderWidth": 2,
            "menuRoundedBorderColor": "#3DF0FF",
            "textPrimary": "#FBEFFF",
            "textSecondary": "#B8FBEFFF",
            "textDisabled": "#5CFBEFFF",
            "textAccent": "#FF5FD2",
            "menuHighlightColor": "#CCB3128A",
            "menuHighlightHold": 0.4,
            "menuSelectedText": "#FFFFFF",
            "menuUnselectedText": "#F3E4FF",
            "menuBorderColor": "#883DF0FF",
            "menuBorderHold": 0.3,
            "separatorActive": "#FF5FD2",
            "separatorInactive": "#449B5CFF",
            "iconActive": "#3DF0FF",
            "iconInactive": "#AAC58BFF",
            "iconDisabled": "#559B5CFF",
            "buttonActiveBackground": "#D9C2188F",
            "buttonActiveForeground": "#FFFFFF",
            "buttonInactiveBackground": "#33FBEFFF",
            "buttonInactiveForeground": "#B3FBEFFF",
            "sliderFillColor": "#FF4FC8",
            "surfaceColor": "#2A1240",
            "surfaceDimColor": "#1A0A2B",
            "cardGradientOpacity": 0.90,
            "graphBorderColor": "#889B5CFF",
            "graphLineColor": "#FF5FD2",
            "graphFillTop": "rgba(255,95,210,0.85)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(255,95,210,0.40)",
            "graphFillBottom": "rgba(255,95,210,0.05)",
            "graphGrid": "rgba(155,92,255,0.45)",
            "graphGlow": "rgba(255,95,210,0.55)",
            "graphTitleFill": "rgba(255,95,210,1.0)",
            "graphXAxisLabel": "rgba(255,95,210,0.90)",
            "graphYAxisLabel": "rgba(255,95,210,0.90)",
            "graphChargingTop": "rgba(61,240,255,0.75)",
            "graphChargingMid": "rgba(61,240,255,0.35)",
            "graphChargingBottom": "rgba(61,240,255,0.05)",
            "graphNowLine": "rgba(255,255,255,0.70)",
            "graphNowText": "rgba(255,255,255,0.90)",
            "graphDayLabel": "rgba(251,239,255,0.75)",
            "gradeLow": "#3DF0FF",
            "gradeMid": "#FFD23D",
            "gradeHigh": "#FF3D6E",
            "healthGood": "#3DF5B0",
            "healthOk": "#FFD23D",
            "healthWarn": "#FF8A3D",
            "healthBad": "#FF3D6E"
        },
        "graphite": {
            "appCenterColor": "#26282C",
            "appOuterColor": "#000000",
            "menuHighlightStyle": "rounded",
            "menuRoundedRadius": 14,
            "menuRoundedBorderWidth": 2,
            "menuRoundedBorderColor": "#FF8A1F",
            "textPrimary": "#F5F5F7",
            "textSecondary": "#B3F5F5F7",
            "textDisabled": "#59F5F5F7",
            "textAccent": "#FF9A3D",
            "menuHighlightColor": "#E6393C42",
            "menuHighlightHold": 0.4,
            "menuSelectedText": "#FFFFFF",
            "menuUnselectedText": "#E6E6EA",
            "menuBorderColor": "#88FF8A1F",
            "menuBorderHold": 0.3,
            "separatorActive": "#FF8A1F",
            "separatorInactive": "#448E8E96",
            "iconActive": "#FF9A3D",
            "iconInactive": "#AA9A9AA2",
            "iconDisabled": "#558E8E96",
            "buttonActiveBackground": "#E6C95200",
            "buttonActiveForeground": "#FFFFFF",
            "buttonInactiveBackground": "#33F5F5F7",
            "buttonInactiveForeground": "#B3F5F5F7",
            "sliderFillColor": "#FF8A1F",
            "surfaceColor": "#232529",
            "surfaceDimColor": "#15161A",
            "cardGradientOpacity": 0.90,
            "graphBorderColor": "#888E8E96",
            "graphLineColor": "#FF9A3D",
            "graphFillTop": "rgba(255,154,61,0.85)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(255,154,61,0.40)",
            "graphFillBottom": "rgba(255,154,61,0.05)",
            "graphGrid": "rgba(142,142,150,0.45)",
            "graphGlow": "rgba(255,154,61,0.55)",
            "graphTitleFill": "rgba(255,154,61,1.0)",
            "graphXAxisLabel": "rgba(255,154,61,0.90)",
            "graphYAxisLabel": "rgba(255,154,61,0.90)",
            "graphChargingTop": "rgba(76,217,123,0.75)",
            "graphChargingMid": "rgba(76,217,123,0.35)",
            "graphChargingBottom": "rgba(76,217,123,0.05)",
            "graphNowLine": "rgba(255,255,255,0.70)",
            "graphNowText": "rgba(255,255,255,0.90)",
            "graphDayLabel": "rgba(245,245,247,0.75)",
            "gradeLow": "#4CD97B",
            "gradeMid": "#FFC23D",
            "gradeHigh": "#FF453A",
            "healthGood": "#4CD97B",
            "healthOk": "#FFC23D",
            "healthWarn": "#FF8A1F",
            "healthBad": "#FF453A"
        },
        "aurora": {
            "appCenterColor": "#0B5560",
            "appOuterColor": "#04041A",
            "menuHighlightStyle": "rounded",
            "menuRoundedRadius": 27,
            "menuRoundedBorderWidth": 0,
            "menuRoundedBorderColor": "transparent",
            "textPrimary": "#F2FFFB",
            "textSecondary": "#B3F2FFFB",
            "textDisabled": "#59F2FFFB",
            "textAccent": "#6BF5C0",
            "menuHighlightColor": "#E65A3DC8",
            "menuHighlightHold": 0.25,
            "menuSelectedText": "#FFFFFF",
            "menuUnselectedText": "#E4F7F4",
            "menuBorderColor": "#66A58CFF",
            "menuBorderHold": 0.3,
            "separatorActive": "#6BF5C0",
            "separatorInactive": "#55A58CFF",
            "iconActive": "#6BF5C0",
            "iconInactive": "#AAA9C7D6",
            "iconDisabled": "#557F9CB0",
            "buttonActiveBackground": "#E60C7A66",
            "buttonActiveForeground": "#FFFFFF",
            "buttonInactiveBackground": "#33C8B8FF",
            "buttonInactiveForeground": "#B3F2FFFB",
            "sliderFillColor": "#35D6A4",
            "surfaceColor": "#0D2B3D",
            "surfaceDimColor": "#071627",
            "cardGradientOpacity": 0.90,
            "graphBorderColor": "#88A58CFF",
            "graphLineColor": "#6BF5C0",
            "graphFillTop": "rgba(107,245,192,0.80)",
            "graphFillHold": 0.30,
            "graphFillMid": "rgba(70,170,210,0.45)",
            "graphFillBottom": "rgba(130,90,255,0.10)",
            "graphGrid": "rgba(165,140,255,0.35)",
            "graphGlow": "rgba(107,245,192,0.50)",
            "graphTitleFill": "rgba(107,245,192,1.0)",
            "graphXAxisLabel": "rgba(190,225,230,0.90)",
            "graphYAxisLabel": "rgba(190,225,230,0.90)",
            "graphChargingTop": "rgba(165,140,255,0.80)",
            "graphChargingMid": "rgba(165,140,255,0.38)",
            "graphChargingBottom": "rgba(165,140,255,0.06)",
            "graphNowLine": "rgba(255,255,255,0.70)",
            "graphNowText": "rgba(255,255,255,0.90)",
            "graphDayLabel": "rgba(242,255,251,0.75)",
            "gradeLow": "#5BE8A6",
            "gradeMid": "#FFD166",
            "gradeHigh": "#FF5C8A",
            "healthGood": "#5BE8A6",
            "healthOk": "#FFD166",
            "healthWarn": "#FF9F5A",
            "healthBad": "#FF5C8A"
        }
    })

    property ConfigurationValue _setting: ConfigurationValue {
        key: "/org/bolideos/settings/theme"
        defaultValue: "classic"
        onValueChanged: theme._follow()
    }

    Component.onCompleted: _follow()

    function _follow() {
        var name = _themes[_setting.value] ? _setting.value : "classic"
        if (name !== currentTheme)
            _load(name)
    }

    // Switches every open app and the shell, and stays after a restart.
    function select(name) {
        if (_themes[name])
            _setting.value = name
    }

    function _load(name) {
        var t = _themes[name]
        currentTheme = name
        var keys = Object.keys(t)
        for (var i = 0; i < keys.length; i++) {
            theme[keys[i]] = t[keys[i]]
        }
        version++
    }

    function themeLabel(key) {
        var labels = { "classic": "Classic", "deepBlue": "Deep Blue", "ember": "Ember", "arctic": "Arctic",
                       "neon": "Neon Dusk", "graphite": "Graphite", "aurora": "Aurora" }
        return labels[key] || key
    }
}
