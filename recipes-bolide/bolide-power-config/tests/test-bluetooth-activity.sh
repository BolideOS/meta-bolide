#!/bin/sh
# Behaviour tests for bolide-bluetooth-activity with a fake bluetoothctl and
# a fake systemctl: no device, no BlueZ.

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$BASE/bolide-power-config/bolide-bluetooth-activity.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-bluetooth-activity.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

fail()
{
    echo "FAIL: $*" >&2
    exit 1
}

cat >"$TMP/systemctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/systemctl.log"
[ "$1 $2 $3" = "is-active --quiet bluetooth.service" ] || exit 3
[ -e "$FAKE_DIR/service-down" ] && exit 3
exit 0
EOF
cat >"$TMP/bluetoothctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/bluetoothctl.log"
[ -e "$FAKE_DIR/ctl-fails" ] && exit 1
case "$1" in
devices) [ "$2" = "Connected" ] || exit 1; cat "$FAKE_DIR/connected" ;;
show) cat "$FAKE_DIR/show" ;;
*) exit 1 ;;
esac
EOF
chmod +x "$TMP/systemctl" "$TMP/bluetoothctl"

export FAKE_DIR="$TMP/state"
export BOLIDE_BLUETOOTHCTL_BIN="$TMP/bluetoothctl"
export BOLIDE_SYSTEMCTL_BIN="$TMP/systemctl"

reset()
{
    rm -rf "$FAKE_DIR"
    mkdir -p "$FAKE_DIR"
    : >"$FAKE_DIR/systemctl.log"
    : >"$FAKE_DIR/bluetoothctl.log"
    : >"$FAKE_DIR/connected"
    printf 'Controller 22:22:11:E8:CA:22 (public)\n\tPowered: yes\n\tDiscovering: no\n' \
        >"$FAKE_DIR/show"
}

# check <expected exit> <description>
check()
{
    rc=0
    sh "$SCRIPT" || rc=$?
    [ "$rc" -eq "$1" ] || fail "$2: exit $rc, expected $1"
}

reset
check 1 "powered, nothing connected, not discovering"

reset
printf 'Device C8:24:78:B6:4D:20 Edifier W820NB Plus\n' >"$FAKE_DIR/connected"
check 0 "a device is connected"

reset
printf 'Controller 22:22:11:E8:CA:22 (public)\n\tPowered: yes\n\tDiscovering: yes\n' \
    >"$FAKE_DIR/show"
check 0 "discovery is running"

reset
touch "$FAKE_DIR/service-down"
printf 'Device C8:24:78:B6:4D:20 Edifier W820NB Plus\n' >"$FAKE_DIR/connected"
check 1 "a stopped service is idle and bluetoothctl is never asked"
[ ! -s "$FAKE_DIR/bluetoothctl.log" ] || fail "must not query bluetoothctl when the service is down"

reset
touch "$FAKE_DIR/ctl-fails"
check 2 "bluetoothctl failing means cannot tell"

reset
: >"$FAKE_DIR/show"
check 2 "no controller listed means cannot tell"

reset
printf 'Controller 22:22:11:E8:CA:22 (public)\n\tPowered: no\n\tDiscovering: no\n' \
    >"$FAKE_DIR/show"
check 1 "an unpowered but present controller is idle"

echo "PASS: bolide-bluetooth-activity"
