#!/usr/bin/env bash
# Audits that the whole alarm patch series stacks with zero fuzz/offset against
# the pinned source, that the presenter has a flat-black mesh with the shared
# wallpaper backdrop, and that the app shows it too and never deletes an alarm
# on a single tap.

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

mapfile -t series < <(grep -o 'file://asteroid-alarmclock-[a-z0-9-]*\.patch' \
    "$APPS/asteroid-alarmclock_%.bbappend" | sed 's|file://||')
[[ ${#series[@]} -gt 0 ]]

for patch_file in "${series[@]}"; do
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

# The backdrop has to sit below the alarm controls so they stay on top.
backdrop_line=$(grep -n 'WallpaperBackdrop {' "$presenter" | head -1 | cut -d: -f1)
control_line=$(grep -nE '^ *(Label|Rectangle|Row|StatusPage) \{' "$presenter" |
    head -1 | cut -d: -f1)
[[ -n $control_line && $backdrop_line -lt $control_line ]]

# The chime must be lowered inside the Audio element, not elsewhere.
awk '/Audio \{/ {a=1} a && /volume: 0.15/ {found=1} a && /^    \}/ {a=0} END {exit !found}' "$presenter"

app="$TMP/alarmclock"
qmllint "$app"/*.qml
grep -Fq 'WallpaperBackdrop {' "$app/main.qml"
! grep -Fq 'deleteAlarm()' "$app/AlarmListItem.qml"
grep -Fq 'RemorseTimer {' "$app/main.qml"

cp "$BASE/tests/tst_alarm_days.qml" "$app/"
QT_QPA_PLATFORM=offscreen qmltestrunner -input "$app/tst_alarm_days.qml"

for name in wallpaper-backdrop quiet-chime app-backdrop delete-undo clear-days; do
    printf '%s\n' "${series[@]}" |
        grep -Fxq "asteroid-alarmclock-$name.patch"
done
echo "alarm patch series audit passed ($revision)"
