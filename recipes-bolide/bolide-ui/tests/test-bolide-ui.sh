#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
LAYER_ROOT=$(cd "$BASE/../.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-ui.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

mkdir -p "$TMP/qml/org/bolide/ui" "$TMP/qml/org/bolide/theme" \
    "$TMP/qml/org/bolide/dictation"
cp "$BASE/tests/mock-dictation/Dictation.qml" "$TMP/qml/org/bolide/dictation/"
# Only what the package installs, so a file missing in the recipe fails here.
for file in $(sed -n 's|^ *file://\([^ ]*\).*|\1|p' "$BASE/bolide-ui_1.0.bb"); do
    case $file in
        theme/*) cp "$BASE/$file" "$TMP/qml/org/bolide/theme/" ;;
        *) cp "$BASE/files/$file" "$TMP/qml/org/bolide/ui/" ;;
    esac
done

grep -Fq 'key: "/org/bolideos/settings/text-size"' \
    "$BASE/files/UiScale.qml"
grep -Fq 'key: "/org/bolideos/settings/control-size"' \
    "$BASE/files/UiScale.qml"
grep -Fq 'key: "/org/bolideos/settings/font-family"' \
    "$BASE/files/UiScale.qml"
grep -Fq 'key: "/org/bolideos/settings/theme"' "$BASE/theme/Theme.qml"
grep -Fq 'singleton UiScale 1.0 UiScale.qml' "$BASE/files/qmldir"
grep -Fq 'WallpaperBackdrop 1.0 WallpaperBackdrop.qml' "$BASE/files/qmldir"
grep -Fq 'key: "/desktop/bolide/background-filename"' \
    "$BASE/files/WallpaperBackdrop.qml"
# The soft look must never need a blur shader or an offscreen pass.
! grep -Eq 'ShaderEffect|FastBlur|GaussianBlur|MultiEffect|layer\.enabled' \
    "$BASE/files/WallpaperBackdrop.qml" "$BASE/files/Keyboard.qml" \
    "$BASE/files/KeyboardVoice.qml"
grep -Fq '${libdir}/qml/org/bolide/ui/' "$BASE/bolide-ui_1.0.bb"
grep -Fq '/usr/lib/qml/org/bolide/ui' "$BASE/bolide-ui_1.0.bb"
grep -Fq '/usr/lib/qml/org/bolide/theme' "$BASE/bolide-ui_1.0.bb"
grep -Fq 'nemo-qml-plugin-configuration' "$BASE/bolide-ui_1.0.bb"
grep -Fq 'bolide-ui' "$BASE/../bolide-shell/bolide-shell_git.bb"
grep -Fq 'bolide-ui' "$BASE/../bolide-fitness/bolide-fitness_git.bb"
grep -Fq 'bolide-ui' \
    "$LAYER_ROOT/recipes-asteroid/qml-asteroid/qml-asteroid_%.bbappend"
grep -Fq 'bolide-ui' \
    "$LAYER_ROOT/recipes-core/image/asteroid-image.bbappend"

command -v qmltestrunner >/dev/null 2>&1 ||
    {
        echo "qmltestrunner is required for the UiScale contract" >&2
        exit 1
    }

# mock-qml also serves the tests of the apps, which bring their own
# org.asteroid.utils; the one in mock-utils is only for here.
for test in tst_ui_scale tst_wallpaper_backdrop tst_theme tst_keyboard; do
    QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 \
    QML2_IMPORT_PATH="$TMP/qml:$BASE/tests/mock-qml:$BASE/tests/mock-utils" \
        qmltestrunner -input "$BASE/tests/$test.qml"
done

