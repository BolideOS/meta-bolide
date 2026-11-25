#!/usr/bin/env bash

set -euo pipefail

BASE=$(cd "$(dirname "$0")/.." && pwd)
LAYER_ROOT=$(cd "$BASE/../.." && pwd)
SOURCE_ROOT=$(cd "$LAYER_ROOT/.." && pwd)
DOWNLOADS=${ASTEROID_DOWNLOADS:-"$SOURCE_ROOT/asteroid/build/downloads/git2"}
COVERAGE="$BASE/asteroid-app-coverage.txt"
APP_PATCHES="$LAYER_ROOT/recipes-asteroid/asteroid-apps/asteroid-accessibility"
APP_BBAPPENDS="$LAYER_ROOT/recipes-asteroid/asteroid-apps"
QML_PATCH="$LAYER_ROOT/recipes-asteroid/qml-asteroid/qml-asteroid/0001-accessible-ui-scale.patch"
QML_REVISION=bbd14a66047627fe39943307ce303a2fc893ba5f
TMP=$(mktemp -d "${TMPDIR:-/tmp}/asteroid-ui-scale.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

command -v qmllint >/dev/null 2>&1 ||
    {
        echo "qmllint is required for the Asteroid QML source audit" >&2
        exit 1
    }

mapfile -t EXPECTED_APPS < <(tail -n +2 "$COVERAGE" | cut -d'|' -f1)
[[ ${#EXPECTED_APPS[@]} -eq 11 ]]
mapfile -t UNIQUE_APPS < <(printf '%s\n' "${EXPECTED_APPS[@]}" | sort -u)
[[ ${#UNIQUE_APPS[@]} -eq 11 ]]

extract_source() {
    local name=$1
    local revision=$2
    local destination=$3
    local repository="$DOWNLOADS/github.com.AsteroidOS.$name.git"

    git --git-dir="$repository" cat-file -e "$revision^{commit}"
    mkdir -p "$destination"
    git --git-dir="$repository" archive "$revision" | tar -x -C "$destination"
}

apply_patch_zero_fuzz() {
    local destination=$1
    local patch_file=$2
    local patch_report

    git -C "$destination" apply --unidiff-zero --check "$patch_file"
    patch_report=$(
        cd "$destination"
        patch -p1 -F0 --dry-run --batch < "$patch_file"
    )
    if grep -Eq '(fuzz|offset)' <<<"$patch_report"; then
        printf 'Patch requires fuzz or offset correction: %s\n%s\n' \
            "$patch_file" "$patch_report" >&2
        exit 1
    fi
    (cd "$destination" && patch -p1 -F0 --batch < "$patch_file" >/dev/null)
}

lint_patched_qml() {
    local destination=$1
    local patch_file=$2
    local relative
    local -a paths=()
    local -a files=()

    mapfile -t paths < <(
        sed -n 's#^diff --git a/\([^ ]*\) b/.*#\1#p' "$patch_file"
    )
    for relative in "${paths[@]}"; do
        [[ -f "$destination/$relative" ]]
        files+=("$destination/$relative")
    done
    qmllint "${files[@]}"
}

remaining_pixel_sizes() {
    local name=$1
    local destination=$2
    local matches

    matches=$(
        grep -RInE 'pixelSize:' "$destination" --include='*.qml' 2>/dev/null |
            sed "s#${destination}/##" |
            grep -v 'UiScale.textPx' |
            grep -v 'fittedPixelSize' |
            grep -v 'labelFontSize' |
            grep -v 'valueFontSize' |
            grep -v 'textField.fontPixelSize' |
            grep -v 'textArea.fontPixelSize' |
            grep -v '/Dims.qml:' \
            || true
    )

    case "$name" in
        asteroid-hrm)
            matches=$(printf '%s\n' "$matches" |
                grep -vF 'font.pixelSize: Dims.h(7)' |
                grep -vF 'font.pixelSize: pulseWidth' || true)
            ;;
        asteroid-weather)
            matches=$(printf '%s\n' "$matches" |
                grep -vF 'pixelSize: Dims.w(6)' |
                grep -vF 'pixelSize: Dims.h(6)' || true)
            ;;
    esac

    printf '%s' "$matches"
}

qml_source="$TMP/qml-asteroid"
extract_source qml-asteroid "$QML_REVISION" "$qml_source"
apply_patch_zero_fuzz "$qml_source" "$QML_PATCH"
lint_patched_qml "$qml_source" "$QML_PATCH"
grep -Fq 'UiScale.textPx(Dims.defaultFontSize)' \
    "$qml_source/src/controls/qml/Label.qml"
grep -Fq 'UiScale.controlPx(Dims.l(20))' \
    "$qml_source/src/controls/qml/IconButton.qml"
grep -Fq 'fontFamily: UiScale.fontFamily' \
    "$qml_source/src/controls/qml/TextBase.qml"
grep -Fq 'bolide-ui' \
    "$LAYER_ROOT/recipes-asteroid/qml-asteroid/qml-asteroid_%.bbappend"
grep -Fq 'file://0001-accessible-ui-scale.patch' \
    "$LAYER_ROOT/recipes-asteroid/qml-asteroid/qml-asteroid_%.bbappend"
[[ -z $(remaining_pixel_sizes qml-asteroid "$qml_source") ]]

while IFS='|' read -r package revision coverage patch_file scope; do
    [[ "$package" == "package" ]] && continue

    source_dir="$TMP/$package"
    extract_source "$package" "$revision" "$source_dir"

    if [[ "$patch_file" != "-" ]]; then
        patch_path="$APP_PATCHES/$patch_file"
        bbappend="$APP_BBAPPENDS/${package}_%.bbappend"
        [[ -f "$patch_path" ]]
        [[ -f "$bbappend" ]]
        grep -Fq "$patch_file" "$bbappend"
        grep -Fq 'bolide-ui' "$bbappend"
        apply_patch_zero_fuzz "$source_dir" "$patch_path"
        lint_patched_qml "$source_dir" "$patch_path"
        grep -RqF 'import org.bolide.ui 1.0' "$source_dir" --include='*.qml'
    fi

    remaining=$(remaining_pixel_sizes "$package" "$source_dir")
    if [[ -n "$remaining" ]]; then
        printf 'Unexpected unscaled text in %s:\n%s\n' "$package" "$remaining" >&2
        exit 1
    fi

    case "$package" in
        asteroid-calculator)
            grep -q 'rows: 4' "$source_dir/src/main.qml"
            grep -q 'columns: 5' "$source_dir/src/main.qml"
            grep -q 'function fittedPixelSize' "$source_dir/src/Display.qml"
            grep -q 'var requested = UiScale.textPx(basePixelSize)' \
                "$source_dir/src/Display.qml"
            grep -q 'onTextSizeChanged: displayText.refitText()' "$source_dir/src/Display.qml"
            grep -q 'displayMetrics.width > displayText.width' "$source_dir/src/Display.qml"
            ;;
        asteroid-flashlight)
            ! grep -RqE 'pixelSize:' "$source_dir" --include='*.qml'
            grep -q 'width: flashOn ? Dims.w(100)' "$source_dir/src/main.qml"
            grep -q 'anchors.fill: flashCircle' "$source_dir/src/main.qml"
            ;;
        asteroid-hrm)
            grep -q 'font.pixelSize: Dims.h(7)' "$source_dir/src/main.qml"
            grep -q 'font.pixelSize: pulseWidth' "$source_dir/src/main.qml"
            ;;
        asteroid-weather)
            grep -q 'pixelSize: Dims.w(6)' "$source_dir/src/main.qml"
            grep -q 'pixelSize: Dims.h(6)' "$source_dir/src/main.qml"
            ;;
    esac

    printf '%-24s %-28s %s\n' "$package" "$revision" "$coverage"
done < "$COVERAGE"
