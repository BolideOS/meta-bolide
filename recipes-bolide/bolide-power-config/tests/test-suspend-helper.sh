#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
HELPER="$BASE/bolide-power-config/suspend-helper.sh"
UNIT="$BASE/bolide-power-config/suspend-helper.service"
grep -q 'org.freedesktop.DBus.NameHasOwner' "$HELPER"
grep -q 'org.freedesktop.DBus.Introspectable.Introspect' "$HELPER" || {
    echo "suspend helper has no real compositor acknowledgement" >&2
    exit 1
}
owner_probe_line=$(grep -n 'org.freedesktop.DBus.NameHasOwner' \
    "$HELPER" | head -1 | cut -d: -f1)
interface_probe_line=$(grep -n \
    'org.freedesktop.DBus.Introspectable.Introspect' \
    "$HELPER" | head -1 | cut -d: -f1)
[ "$owner_probe_line" -lt "$interface_probe_line" ] || {
    echo "compositor interface probe is not gated by NameHasOwner" >&2
    exit 1
}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-suspend.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

export BOLIDE_SYSTEMCTL_BIN="$TMP/systemctl"
export BOLIDE_DBUS_SEND_BIN="$TMP/dbus-send"
export BOLIDE_LOGGER_BIN="$TMP/logger"
export BOLIDE_AUTOSLEEP_FILE="$TMP/autosleep"
export BOLIDE_WAKE_LOCK_FILE="$TMP/wake_lock"
export BOLIDE_SUSPEND_POLICY_FILE="$TMP/policy.conf"

: > "$BOLIDE_AUTOSLEEP_FILE"
: > "$BOLIDE_WAKE_LOCK_FILE"
: > "$TMP/events.log"

cat > "$BOLIDE_LOGGER_BIN" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$TEST_ROOT/events.log"
EOF

cat > "$BOLIDE_SYSTEMCTL_BIN" <<'EOF'
#!/bin/sh
case "$1:$2" in
    is-active:mce.service)
        exit 0
        ;;
    restart:mce.service)
        echo restart-mce >> "$TEST_ROOT/events.log"
        : > "$TEST_ROOT/mce.restarted"
        exit 0
        ;;
esac
exit 0
EOF

cat > "$BOLIDE_DBUS_SEND_BIN" <<'EOF'
#!/bin/sh
case "$*" in
    *org.freedesktop.DBus.NameHasOwner*org.nemomobile.compositor*)
        echo compositor-ready >> "$TEST_ROOT/events.log"
        if [ "${TEST_COMPOSITOR_READY:-1}" -eq 1 ]; then
            echo 'boolean true'
            exit 0
        fi
        echo 'boolean false'
        exit 0
        ;;
    *org.nemomobile.compositor*org.freedesktop.DBus.Introspectable.Introspect*)
        count=0
        [ ! -r "$TEST_ROOT/compositor-ack.count" ] ||
            count=$(cat "$TEST_ROOT/compositor-ack.count")
        count=$((count + 1))
        printf '%s\n' "$count" > "$TEST_ROOT/compositor-ack.count"
        echo compositor-interface-ready >> "$TEST_ROOT/events.log"
        required=${TEST_COMPOSITOR_ACKS_REQUIRED:-1}
        if [ "$count" -ge "$required" ] &&
            { [ ! -f "$TEST_ROOT/mce.restarted" ] ||
                [ "${TEST_COMPOSITOR_ACK_AFTER_RESTART:-1}" -eq 1 ]; }; then
            echo 'string "<interface name=\"org.nemomobile.compositor\">'\
                 '</interface>"'
            exit 0
        fi
        echo 'string "<node/>"'
        exit 1
        ;;
    *com.nokia.mce.request.get_display_status*)
        echo mce-ready >> "$TEST_ROOT/events.log"
        exit 0
        ;;
    *)
        exit 1
        ;;
esac
EOF

chmod +x "$BOLIDE_LOGGER_BIN" "$BOLIDE_SYSTEMCTL_BIN" "$BOLIDE_DBUS_SEND_BIN"
export TEST_ROOT="$TMP"

grep -q '^Wants=.*mce.service.*bolide-powerd.service' "$UNIT"
grep -q '^After=.*bolide-powerd.service.*bolide-user-lifecycle-init.service.*bolide-user-warm.service' \
    "$UNIT"
grep -q '^Requires=.*bolide-user-lifecycle-init.service.*bolide-user-warm.service' \
    "$UNIT"
if grep -q '^Requires=.*mce.service' "$UNIT"; then
    echo "suspend helper still Requires MCE" >&2
    exit 1
fi

cat > "$BOLIDE_SUSPEND_POLICY_FILE" <<'EOF'
BOLIDE_MCE_RESTART_AFTER_COMPOSITOR_READY=1
BOLIDE_COMPOSITOR_WAIT_SECONDS=1
BOLIDE_MCE_LIVENESS_WAIT_SECONDS=2
BOLIDE_MCE_WAKELOCK_SETTLE_SECONDS=0
EOF

run_helper()
{
    state_dir=$1
    BOLIDE_SUSPEND_STATE_DIR="$state_dir" sh "$HELPER"
}

export TEST_COMPOSITOR_ACKS_REQUIRED=2
run_helper "$TMP/ready-state"
[ "$(cat "$TMP/ready-state/suspend.state")" = active ]
[ "$(cat "$BOLIDE_AUTOSLEEP_FILE")" = mem ]
compositor_line=$(grep -n '^compositor-ready$' "$TMP/events.log" | head -1 | cut -d: -f1)
restart_line=$(grep -n '^restart-mce$' "$TMP/events.log" | head -1 | cut -d: -f1)
[ "$compositor_line" -lt "$restart_line" ]
grep -q '^compositor-interface-ready$' "$TMP/events.log"
unset TEST_COMPOSITOR_ACKS_REQUIRED
rm -f "$TMP/compositor-ack.count" "$TMP/mce.restarted"

rm -f "$BOLIDE_WAKE_LOCK_FILE"
run_helper "$TMP/unobservable-state"
[ "$(cat "$TMP/unobservable-state/suspend.state")" = degraded ]
grep -q 'wake-lock-state-unobservable' "$TMP/unobservable-state/suspend.reason"
: > "$BOLIDE_WAKE_LOCK_FILE"

: > "$TMP/events.log"
printf 'mce_mux\n' > "$BOLIDE_WAKE_LOCK_FILE"
run_helper "$TMP/lock-state"
[ "$(cat "$TMP/lock-state/suspend.state")" = degraded ]
grep -q 'mce-mux-retained-external-unlock-disabled' "$TMP/lock-state/suspend.reason"

: > "$TMP/events.log"
 : > "$BOLIDE_AUTOSLEEP_FILE"
export TEST_COMPOSITOR_READY=0
BOLIDE_COMPOSITOR_WAIT_SECONDS=0
run_helper "$TMP/no-compositor-state"
[ "$(cat "$TMP/no-compositor-state/suspend.state")" = degraded ]
[ ! -s "$BOLIDE_AUTOSLEEP_FILE" ] || {
    echo "autosleep enabled before compositor readiness" >&2
    exit 1
}
if grep -q '^restart-mce$' "$TMP/events.log"; then
    echo "MCE restarted without compositor readiness" >&2
    exit 1
fi

: > "$TMP/events.log"
rm -f "$TMP/compositor-ack.count" "$TMP/mce.restarted"
export TEST_COMPOSITOR_READY=1
export TEST_COMPOSITOR_ACKS_REQUIRED=1
export TEST_COMPOSITOR_ACK_AFTER_RESTART=0
: > "$BOLIDE_AUTOSLEEP_FILE"
if BOLIDE_SUSPEND_STATE_DIR="$TMP/post-restart-ack-state" sh "$HELPER"; then
    echo "compositor acknowledgement failure after MCE restart succeeded" >&2
    exit 1
fi
[ "$(cat "$TMP/post-restart-ack-state/suspend.state")" = faulted ]
[ ! -s "$BOLIDE_AUTOSLEEP_FILE" ] || {
    echo "autosleep enabled before post-restart MCE liveness" >&2
    exit 1
}
grep -q 'mce-liveness-timeout' \
    "$TMP/post-restart-ack-state/suspend.reason"
unset TEST_COMPOSITOR_ACK_AFTER_RESTART

echo "suspend helper branch tests: ok"
