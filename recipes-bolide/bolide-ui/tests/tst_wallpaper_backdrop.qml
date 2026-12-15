import QtQuick 2.12
import QtTest 1.2
import org.bolide.ui 1.0

TestCase {
    id: testCase
    name: "WallpaperBackdrop"

    when: windowShown
    width: 320
    height: 360

    WallpaperBackdrop {
        id: backdrop
        anchors.fill: parent
    }

    function test_solid_wallpaper_resolves_to_its_color() {
        compare(backdrop.solidColorOf("solid:#1A2B3C"), "#1A2B3C")
        compare(backdrop.imageSourceOf("solid:#1A2B3C"), "")
    }

    function test_malformed_solid_is_not_a_color() {
        compare(backdrop.solidColorOf("solid:red"), "")
        compare(backdrop.solidColorOf("solid:#12345"), "")
        compare(backdrop.solidColorOf(undefined), "")
    }

    function test_unset_wallpaper_uses_the_os_default() {
        compare(backdrop.imageSourceOf(""), backdrop.defaultSource)
        compare(backdrop.imageSourceOf(undefined), backdrop.defaultSource)
    }

    function test_animated_wallpaper_falls_back_to_its_still() {
        var root = "file:///usr/share/bolide-shell/wallpapers/full/"
        compare(backdrop.imageSourceOf(root + "000-flatmesh.qml"),
                root + "000-flatmesh.jpg")
    }

    function test_image_wallpaper_is_used_unchanged() {
        var image = "file:///usr/share/bolide-shell/wallpapers/full/"
            + "008-celestial-ascension.jpg"
        compare(backdrop.imageSourceOf(image), image)
    }

    // The soft look must stay free: a tiny decode, loaded off the GUI thread.
    function test_softness_costs_no_extra_rendering() {
        var image = findChild(backdrop, "backdropImage")
        verify(image !== null)
        verify(image.asynchronous)
        verify(image.sourceSize.width > 0 && image.sourceSize.width <= 96)
        verify(image.smooth)
        verify(!image.layer.enabled)
    }

    function test_scrim_matches_the_settings_menu() {
        var scrim = findChild(backdrop, "backdropScrim")
        verify(scrim !== null)
        compare(scrim.opacity, 0.65)
    }

    function test_missing_wallpaper_leaves_a_black_base() {
        var base = findChild(backdrop, "backdropBase")
        verify(base !== null)
        compare(base.color.toString(), "#000000")
    }
}
