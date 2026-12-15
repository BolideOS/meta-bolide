#!/usr/bin/env bash
# Audits that the alarm presenter patch stacks on the accessible-ui patch with
# zero fuzz/offset against the pinned source, and yields a flat-black mesh with
# the shared wallpaper backdrop.

set -euo pipefail

BASE=$(cd "$(dirname "$0")/.." && pwd)
LAYER_ROOT=$(cd "$BASE/../.." && pwd)
SOURCE_ROOT=$(cd "$LAYER_ROOT/.." && pwd)
DOWNLOADS=${ASTEROID_DOWNLOADS:-"$SOURCE_ROOT/asteroid/build/downloads/git2"}
APPS="$LAYER_ROOT/recipes-asteroid/asteroid-apps"
PATCHES="$APPS/asteroid-accessibility"
BASE_RECIPE="$SOURCE_ROOT/asteroid/src/meta-asteroid/recipes-asteroid/asteroid-apps/asteroid-alarmclock_2.1.bb"
MIRROR="$DOWNLOADS/github.com.AsteroidOS.asteroid-alarmclock.git"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/alarm-backdrop.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

revision=$(sed -n 's/^SRCREV *= *"\([0-9a-f]\{40\}\)".*/\1/p' "$BASE_RECIPE")
[[ -n $revision ]]

git --git-dir="$MIRROR" cat-file -e "$revision^{commit}"
git --git-dir="$MIRROR" archive "$revision" | tar -x -C "$TMP"

for patch_file in asteroid-alarmclock-accessible-ui.patch \
    asteroid-alarmclock-wallpaper-backdrop.patch \
    asteroid-alarmclock-quiet-chime.patch; do
    git -C "$TMP" apply --unidiff-zero --check "$PATCHES/$patch_file"
    report=$(cd "$TMP" && patch -p1 -F0 --batch < "$PATCHES/$patch_file")
    if grep -Eq '(fuzz|offset)' <<<"$report"; then
        printf 'Patch requires fuzz or offset correction: %s\n%s\n' \
            "$patch_file" "$report" >&2
        exit 1
    fi
done

presenter="$TMP/alarmpresenter/main.qml"
qmllint "$presenter"
grep -Fq 'centerColor: "#000000"' "$presenter"
grep -Fq 'outerColor: "#000000"' "$presenter"
! grep -Fq '#333333' "$presenter"
grep -Fq 'WallpaperBackdrop {' "$presenter"
grep -Fq 'import org.bolide.ui 1.0' "$presenter"

# The backdrop has to sit below StatusPage so the alarm controls stay on top.
backdrop_line=$(grep -n 'WallpaperBackdrop {' "$presenter" | head -1 | cut -d: -f1)
status_line=$(grep -n 'StatusPage' "$presenter" | head -1 | cut -d: -f1)
[[ $backdrop_line -lt $status_line ]]

# The chime must be lowered inside the Audio element, not elsewhere.
awk '/Audio \{/ {a=1} a && /volume: 0.15/ {found=1} a && /^    \}/ {a=0} END {exit !found}' "$presenter"

grep -Fq 'file://asteroid-alarmclock-wallpaper-backdrop.patch' \
    "$APPS/asteroid-alarmclock_%.bbappend"
grep -Fq 'file://asteroid-alarmclock-quiet-chime.patch' \
    "$APPS/asteroid-alarmclock_%.bbappend"
echo "alarm backdrop patch audit passed ($revision)"
