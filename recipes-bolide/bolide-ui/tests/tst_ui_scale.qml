import QtQuick 2.12
import QtTest 1.2
import org.bolide.ui 1.0

TestCase {
    name: "UiScale"

    when: windowShown

    function init() {
        UiScale.textSize = "standard"
        UiScale.controlSize = "standard"
        UiScale.fontFamily = ""
    }

    function test_defaults_and_font_contract() {
        compare(UiScale.textSize, "standard")
        compare(UiScale.controlSize, "standard")
        compare(UiScale.fontFamily, "")

        UiScale.fontFamily = "Noto Sans"
        compare(UiScale.fontFamily, "Noto Sans")
        UiScale.fontFamily = ""
        compare(UiScale.fontFamily, "")
    }

    function test_text_scaling() {
        compare(UiScale.textPx(12), 12)
        UiScale.textSize = "large"
        compare(UiScale.textPx(12), 15)
        UiScale.textSize = "extra-large"
        compare(UiScale.textPx(12), 18)
        compare(UiScale.textPx(0), 0)
    }

    function test_control_minimums_preserve_larger_base() {
        compare(UiScale.controlPx(10), 44)
        UiScale.controlSize = "large"
        compare(UiScale.controlPx(10), 52)
        UiScale.controlSize = "extra-large"
        compare(UiScale.controlPx(10), 60)
        compare(UiScale.controlPx(64), 64)
    }

    function test_invalid_sizes_are_explicitly_normalized() {
        UiScale.textSize = "tiny"
        compare(UiScale.textSize, "standard")
        UiScale.controlSize = "touch"
        compare(UiScale.controlSize, "standard")
    }
}

