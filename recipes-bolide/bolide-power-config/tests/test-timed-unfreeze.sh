#!/bin/sh
# Behaviour tests for bolide-timed-unfreeze with a fake busctl: no device, no
# D-Bus. The script must emit the startup signal that releases timed's frozen
# event machine, wait for timed to own its bus name first, and never fail.

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
FILES="$BASE/bolide-power-config"
SCRIPT="$FILES/bolide-timed-unfreeze.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-timed-unfreeze.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

fail()
{
    echo "FAIL: $*" >&2
    exit 1
}

cat >"$TMP/busctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/busctl.log"
case "$*" in
*status*)
    n=$(cat "$FAKE_DIR/status-count" 2>/dev/null || echo 0)
    echo $((n + 1)) >"$FAKE_DIR/status-count"
    [ "$n" -ge "${FAKE_NAME_AFTER:-0}" ] || exit 1
    ;;
*emit*) [ -e "$FAKE_DIR/emit-fails" ] && exit 1 ;;
esac
exit 0
EOF
chmod +x "$TMP/busctl"

export FAKE_DIR="$TMP/state"
export BOLIDE_BUSCTL_BIN="$TMP/busctl"
export BOLIDE_TIMED_UNFREEZE_STEP_SECONDS=0.01
export BOLIDE_TIMED_UNFREEZE_REPEAT_SECONDS=0.01
mkdir -p "$FAKE_DIR"

# Name already owned: both emits happen, targeting the USER-mode signal.
sh "$SCRIPT" || fail "script failed when timed is ready"
emits=$(grep -c -- "--system emit /com/nokia/startup/signal com.nokia.startup.signal desktop_visible" "$FAKE_DIR/busctl.log")
[ "$emits" -eq 2 ] || fail "expected 2 desktop_visible emits, got $emits"

# Name appears late: the signal is only emitted after timed owns com.nokia.time.
rm -f "$FAKE_DIR/busctl.log" "$FAKE_DIR/status-count"
FAKE_NAME_AFTER=4 sh "$SCRIPT" || fail "script failed when timed is slow"
first_emit=$(grep -n "emit" "$FAKE_DIR/busctl.log" | head -1 | cut -d: -f1)
statuses_before=$(head -n "$((first_emit - 1))" "$FAKE_DIR/busctl.log" | grep -c "status com.nokia.time")
[ "$statuses_before" -ge 5 ] || fail "emitted before timed owned its name ($statuses_before checks)"

# timed never appears: the wait is bounded and the script still exits 0.
rm -f "$FAKE_DIR/busctl.log" "$FAKE_DIR/status-count"
FAKE_NAME_AFTER=100000 BOLIDE_TIMED_UNFREEZE_WAIT_STEPS=3 sh "$SCRIPT" \
    || fail "script failed when timed never appeared"
grep -q "emit" "$FAKE_DIR/busctl.log" || fail "no emit when the name wait timed out"

# A refused emit must not fail the timed unit.
touch "$FAKE_DIR/emit-fails"
sh "$SCRIPT" || fail "script failed when emit is refused"

echo "PASS: bolide-timed-unfreeze"
