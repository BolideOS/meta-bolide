/*
 * AppColors.qml: what the apps draw with, in the colours of the theme.
 *
 * Every colour is opaque: text, lines and buttons never show what is behind
 * them. A colour that means something (an alarm, a deletion, a heart rate
 * zone) stays the same in every theme.
 */

pragma Singleton

import QtQuick 2.12
import org.bolide.theme 1.0

QtObject {
    // `top` as it looks on `bottom`.
    function over(top, bottom) {
        return mix(bottom, Qt.rgba(top.r, top.g, top.b, 1), top.a)
    }

    function mix(from, to, share) {
        return Qt.rgba(from.r + (to.r - from.r) * share,
                       from.g + (to.g - from.g) * share,
                       from.b + (to.b - from.b) * share, 1)
    }

    readonly property color text: Theme.textPrimary
    readonly property color textSoft: over(Theme.textSecondary, rowFill)
    readonly property color accent: Theme.textAccent
    readonly property color accentText: "#101010"

    readonly property color rowFill: over(Theme.surfaceColor, Theme.appCenterColor)
    readonly property color rowFillActive: mix(rowFill, primaryFill, 0.45)
    readonly property color barFill: over(Theme.surfaceDimColor, Theme.appCenterColor)
    readonly property color line: mix(rowFill, text, 0.25)

    readonly property color buttonFill: over(Theme.buttonInactiveBackground, rowFill)
    readonly property color buttonFillPressed: mix(buttonFill, text, 0.2)

    // The one button or block that matters most.
    readonly property color primaryFill: over(Theme.buttonActiveBackground, rowFill)
    readonly property color primaryFillPressed: mix(primaryFill, text, 0.2)
    readonly property color primaryText: Theme.buttonActiveForeground

    readonly property color trackFill: mix(rowFill, text, 0.15)
    readonly property color trackValue: Theme.sliderFillColor

    readonly property color danger: "#FF8A80"
    readonly property color dangerFill: "#7A1F18"
    readonly property color dangerFillPressed: "#9C2A21"
    readonly property color dangerText: "#FFFFFF"
}
