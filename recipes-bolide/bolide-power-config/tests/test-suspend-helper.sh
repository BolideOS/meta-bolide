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
    is-active:bolide-powerd.service)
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
        if [ "$count" -ge "$required" ]; then
            echo 'string "<interface name=\"org.nemomobile.compositor\">'\
                 '<interface name=\"org.bolideos.Compositor.Power1\">'\
                 '</interface>"'
            exit 0
        fi
        echo 'string "<node/>"'
        exit 1
        ;;
    *org.bolideos.powerd.ProfileManager.GetDisplayState*)
        if [ "${TEST_POWERD_READY:-1}" -eq 1 ]; then
            echo powerd-ready >> "$TEST_ROOT/events.log"
            echo 'string "{"state_status":"applied"}"'
            exit 0
        fi
        exit 1
        ;;
    *)
        exit 1
        ;;
esac
EOF

chmod +x "$BOLIDE_LOGGER_BIN" "$BOLIDE_SYSTEMCTL_BIN" "$BOLIDE_DBUS_SEND_BIN"
export TEST_ROOT="$TMP"

grep -q '^Wants=.*bolide-powerd.service' "$UNIT"
grep -q '^After=.*bolide-powerd.service.*bolide-user-lifecycle-init.service.*bolide-user-warm.service' \
    "$UNIT"
grep -q '^Wants=.*bolide-user-lifecycle-init.service.*bolide-user-warm.service' \
    "$UNIT"
if grep -Eq '^(Requires|Requisite|BindsTo|PartOf)=.*bolide-user-(lifecycle-init|warm)\.service' \
    "$UNIT"; then
    echo "suspend helper hard-depends on lifecycle/warm success" >&2
    exit 1
fi
if grep -q 'mce.service' "$UNIT"; then
    echo "suspend helper still depends on MCE" >&2
    exit 1
fi

cat > "$BOLIDE_SUSPEND_POLICY_FILE" <<'EOF'
BOLIDE_COMPOSITOR_WAIT_SECONDS=1
BOLIDE_NATIVE_OWNER_WAIT_SECONDS=2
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
powerd_line=$(grep -n '^powerd-ready$' "$TMP/events.log" | head -1 | cut -d: -f1)
[ "$compositor_line" -lt "$powerd_line" ]
grep -q '^compositor-interface-ready$' "$TMP/events.log"
unset TEST_COMPOSITOR_ACKS_REQUIRED
rm -f "$TMP/compositor-ack.count"

rm -f "$BOLIDE_WAKE_LOCK_FILE"
run_helper "$TMP/unobservable-state"
[ "$(cat "$TMP/unobservable-state/suspend.state")" = degraded ]
grep -q 'wake-lock-state-unobservable' "$TMP/unobservable-state/suspend.reason"
: > "$BOLIDE_WAKE_LOCK_FILE"

: > "$TMP/events.log"
printf 'mce_mux\n' > "$BOLIDE_WAKE_LOCK_FILE"
run_helper "$TMP/ignored-legacy-lock-state"
[ "$(cat "$TMP/ignored-legacy-lock-state/suspend.state")" = active ]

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
if grep -q '^powerd-ready$' "$TMP/events.log"; then
    echo "powerd checked without compositor readiness" >&2
    exit 1
fi

: > "$TMP/events.log"
rm -f "$TMP/compositor-ack.count"
export TEST_COMPOSITOR_READY=1
export TEST_COMPOSITOR_ACKS_REQUIRED=1
export TEST_POWERD_READY=0
: > "$BOLIDE_AUTOSLEEP_FILE"
if BOLIDE_SUSPEND_STATE_DIR="$TMP/post-restart-ack-state" sh "$HELPER"; then
    echo "missing native powerd owner succeeded" >&2
    exit 1
fi
[ "$(cat "$TMP/post-restart-ack-state/suspend.state")" = faulted ]
[ ! -s "$BOLIDE_AUTOSLEEP_FILE" ] || {
    echo "autosleep enabled before post-restart MCE liveness" >&2
    exit 1
}
grep -q 'native-powerd-compositor-timeout' \
    "$TMP/post-restart-ack-state/suspend.reason"
unset TEST_POWERD_READY

echo "suspend helper branch tests: ok"
