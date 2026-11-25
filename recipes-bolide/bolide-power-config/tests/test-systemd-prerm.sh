#!/bin/sh

set -eu

LAYER_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
SOURCE_DIR=$(CDPATH= cd -- "$LAYER_DIR/.." && pwd)
IPK_ROOT="$SOURCE_DIR/asteroid/build/tmp/deploy/ipk/armv7vehf-neon"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/systemctl" <<'EOF'
#!/bin/sh
if [ "$#" -eq 0 ]; then
    exit 0
fi
case "$1:$FAKE_SYSTEMCTL_FAIL" in
    stop:stop|disable:disable)
        exit 37
        ;;
esac
exit 0
EOF
chmod +x "$TMP/systemctl"

extract_prerm()
{
    local ipk=$1
    local output=$2
    ar p "$ipk" control.tar.gz > "$TMP/control.tar.gz"
    tar -xOzf "$TMP/control.tar.gz" ./prerm > "$output"
    chmod +x "$output"
}

assert_prerm()
{
    local ipk=$1
    local name=$2
    local prerm="$TMP/$name.prerm"
    extract_prerm "$ipk" "$prerm"
    awk '
        /^[[:space:]]*set -e[[:space:]]*$/ {
            set_e_line = NR
        }
        /systemctl/ && !systemctl_line {
            systemctl_line = NR
        }
        END {
            exit !(set_e_line && systemctl_line &&
                   set_e_line < systemctl_line)
        }
    ' "$prerm" || {
        echo "$name prerm lacks set -e before systemctl" >&2
        exit 1
    }
    tail -n 1 "$prerm" | grep -Eq '^[[:space:]]*:$' || {
        echo "$name prerm has no bare-success tail" >&2
        exit 1
    }
    FAKE_SYSTEMCTL_FAIL= \
        PATH="$TMP:$PATH" sh "$prerm"
    if FAKE_SYSTEMCTL_FAIL=stop \
        PATH="$TMP:$PATH" sh "$prerm"; then
        echo "$name prerm hid a stop failure" >&2
        exit 1
    fi
    if FAKE_SYSTEMCTL_FAIL=disable \
        PATH="$TMP:$PATH" sh "$prerm"; then
        echo "$name prerm hid a disable failure" >&2
        exit 1
    fi
}

POWERD_IPK=${1:-$(find "$IPK_ROOT" -maxdepth 1 \
    -name 'bolide-powerd_*.ipk' -print -quit)}
POWER_CONFIG_IPK=${2:-$(find "$IPK_ROOT" -maxdepth 1 \
    -name 'bolide-power-config_*.ipk' -print -quit)}

[ -n "$POWERD_IPK" ] && [ -f "$POWERD_IPK" ] || {
    echo "bolide-powerd IPK is missing" >&2
    exit 1
}
[ -n "$POWER_CONFIG_IPK" ] && [ -f "$POWER_CONFIG_IPK" ] || {
    echo "bolide-power-config IPK is missing" >&2
    exit 1
}

assert_prerm "$POWERD_IPK" bolide-powerd
assert_prerm "$POWER_CONFIG_IPK" bolide-power-config
echo "systemd prerm extraction tests: ok"
