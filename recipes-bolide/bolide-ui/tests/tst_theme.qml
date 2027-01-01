import QtQuick 2.12
import QtTest 1.2
import org.bolide.theme 1.0

TestCase {
    name: "Theme"

    property color follower: AppColors.accent

    function luminance(c) {
        function channel(v) {
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    function verifyReadable(front, back, least, what) {
        var a = luminance(front), b = luminance(back)
        var contrast = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
        verify(contrast >= least, what + ": " + contrast.toFixed(2) + " < " + least)
    }

    function init() {
        Theme.select("classic")
    }

    function test_unknown_theme_is_classic() {
        Theme.select("graphite")
        Theme._setting.value = "gone"
        compare(Theme.currentTheme, "classic")
        compare(Theme.textAccent, "#ffffff")
        Theme.select("gone too")
        compare(Theme._setting.value, "gone")
    }

    function test_every_theme_sets_every_value() {
        var tables = Theme._themes
        compare(Object.keys(tables).sort(), Theme.themeNames.slice().sort())
        var all = Object.keys(tables.classic).sort()
        for (var name in tables) {
            compare(Object.keys(tables[name]).sort(), all, name)
            verify(Theme.themeLabel(name) !== name, name)
            Theme.select(name)
            for (var key in tables[name]) {
                var value = tables[name][key]
                if (typeof Theme[key] === "object")
                    verify(Qt.colorEqual(Theme[key], value), name + "." + key)
                else
                    compare(Theme[key], value, name + "." + key)
            }
        }
    }

    // Another process changes the setting: whatever is open follows.
    function test_follows_the_setting() {
        var before = Theme.version
        Theme._setting.value = "graphite"
        compare(Theme.currentTheme, "graphite")
        compare(follower, "#ff9a3d")
        compare(Theme.version, before + 1)
        Theme._setting.value = "aurora"
        compare(follower, "#6bf5c0")
    }

    function test_every_theme_is_readable_data() {
        return Theme.themeNames.map(function(name) { return { "tag": name } })
    }

    function test_every_theme_is_readable(data) {
        Theme.select(data.tag)
        compare(Theme.currentTheme, data.tag)
        for (var role in AppColors) {
            if (AppColors[role].a !== undefined)
                compare(AppColors[role].a, 1, role)
        }
        // What Application draws: darkened at the top.
        var top = Qt.darker(Theme.appCenterColor, 1.6)
        var backs = { "top": top, "bottom": Theme.appOuterColor,
                      "row": AppColors.rowFill, "bar": AppColors.barFill }
        for (var back in backs) {
            verifyReadable(AppColors.text, backs[back], 7, "text on " + back)
            verifyReadable(AppColors.textSoft, backs[back], 4.5, "soft text on " + back)
            verifyReadable(AppColors.accent, backs[back], 4.5, "accent on " + back)
            verifyReadable(AppColors.danger, backs[back], 4.5, "danger on " + back)
        }
        verifyReadable(AppColors.text, AppColors.rowFillActive, 4.5, "text on the chosen row")
        verifyReadable(AppColors.accent, AppColors.rowFillActive, 3, "accent on the chosen row")
        verifyReadable(AppColors.text, AppColors.buttonFill, 4.5, "text on a button")
        verifyReadable(AppColors.accent, AppColors.buttonFill, 3, "accent on a button")
        verifyReadable(AppColors.text, AppColors.buttonFillPressed, 3, "text on a pressed button")
        verifyReadable(AppColors.primaryText, AppColors.primaryFill, 4.5, "main button")
        verifyReadable(AppColors.primaryText, AppColors.primaryFillPressed, 3, "pressed main button")
        verifyReadable(AppColors.accentText, AppColors.accent, 7, "text on the accent")
        verifyReadable(AppColors.accentText, AppColors.text, 7, "a key held down")
        verifyReadable(AppColors.dangerText, AppColors.dangerFill, 7, "text on a delete button")
        verifyReadable(AppColors.trackValue, AppColors.trackFill, 3, "bar on its track")
    }
}
