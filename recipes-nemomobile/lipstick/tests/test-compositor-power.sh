#!/bin/sh

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
RECIPE_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
LAYER_DIR=$(CDPATH= cd -- "$RECIPE_DIR/../.." && pwd)
FIXTURE_DIR="$SCRIPT_DIR/compositor-power"
CACHE="${LIPSTICK_CACHE:-/mnt/code/sources/bolideos/asteroid/build/downloads/git2/github.com.AsteroidOS.lipstick.git}"
PINNED_COMMIT="b9962d7c81473f6fda1479ae3405fd6f112c6195"
BASE_PATCH_DIR="${LIPSTICK_BASE_PATCH_DIR:-$LAYER_DIR/../meta-asteroid/recipes-nemomobile/lipstick/lipstick}"
WORK="$SCRIPT_DIR/.compositor-power-work"
SOURCE="$WORK/source"
BUILD="$WORK/build"

cleanup()
{
    if [ "${KEEP_COMPOSITOR_POWER_WORK:-0}" -ne 1 ]; then
        rm -rf "$WORK"
    fi
}
trap cleanup EXIT HUP INT TERM

for command in dbus-run-session git make qmake tar; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "ERROR: required command not found: $command" >&2
        exit 1
    fi
done

if [ ! -d "$CACHE" ]; then
    echo "ERROR: Lipstick cache not found: $CACHE" >&2
    exit 1
fi
git --git-dir="$CACHE" cat-file -e "$PINNED_COMMIT^{commit}" 2>/dev/null || {
    echo "ERROR: pinned Lipstick commit missing from cache: $PINNED_COMMIT" >&2
    exit 1
}

rm -rf "$WORK"
mkdir -p "$SOURCE" "$BUILD"
git --git-dir="$CACHE" archive --format=tar \
    --output="$WORK/lipstick.tar" "$PINNED_COMMIT"
tar -xf "$WORK/lipstick.tar" -C "$SOURCE"
git -C "$SOURCE" init --quiet
git -C "$SOURCE" add -A

set -- \
    "$BASE_PATCH_DIR/0001-Disables-tests-and-doc.patch" \
    "$BASE_PATCH_DIR/0002-notificationcategories-use-ion-icons.patch" \
    "$BASE_PATCH_DIR/0003-Disable-USB-mode-notifications-on-connect.patch" \
    "$BASE_PATCH_DIR/0004-ScreenshotService-Use-system-bus-to-workaround-the-s.patch" \
    "$BASE_PATCH_DIR/0005-BluetoothAgent-Advertise-less-hardware-capabilities-.patch" \
    "$BASE_PATCH_DIR/0006-compositor-Register-DBus-object-before-acquiring-bus.patch" \
    "$RECIPE_DIR/lipstick/0007-homeapplication-signal-selfpipe.patch" \
    "$RECIPE_DIR/lipstick/0008-bolide-compositor-power-control.patch" \
    "$RECIPE_DIR/lipstick/0009-compositor-initialise-the-ambient-mode-flag.patch"

for patch in "$@"; do
    if [ ! -f "$patch" ]; then
        echo "ERROR: patch not found: $patch" >&2
        exit 1
    fi
    (
        cd "$SOURCE"
        git apply --check "$patch"
        git apply "$patch"
    )
done

grep -Fq \
    'Q_CLASSINFO("D-Bus Interface", "org.bolideos.Compositor.Power1")' \
    "$SOURCE/src/compositor/bolidecompositorpoweradaptor.h"
grep -Fq 'm_bolidePowerAdaptor = new BolideCompositorPowerAdaptor' \
    "$SOURCE/src/compositor/lipstickcompositor.cpp"
grep -Fq 'clock_gettime(CLOCK_MONOTONIC, &timestamp)' \
    "$SOURCE/src/compositor/bolidecompositorpoweradaptor.cpp"

cp "$FIXTURE_DIR/compositor-power.pro" "$BUILD/"
cp "$FIXTURE_DIR/lipstickcompositor.h" "$BUILD/"
cp "$FIXTURE_DIR/tst_compositor_power.cpp" "$BUILD/"
cp "$SOURCE/src/compositor/bolidecompositorpoweradaptor.h" "$BUILD/"
cp "$SOURCE/src/compositor/bolidecompositorpoweradaptor.cpp" "$BUILD/"

(
    cd "$BUILD"
    qmake compositor-power.pro >/dev/null
    make --quiet -j2
)

binary="$BUILD/tst-bolide-compositor-power"
echo "Lipstick source: $PINNED_COMMIT"
echo "Applied patch stack: 0001 through 0009"
for scenario in authorization mce mce-compat owner-loss live-owner-handoff trace-off trace-on; do
    echo "Testing $scenario"
    dbus-run-session -- "$binary" "$scenario"
done

echo "PASS: Lipstick compositor Power1 receiver validation"
