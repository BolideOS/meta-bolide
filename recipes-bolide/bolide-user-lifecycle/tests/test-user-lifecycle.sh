#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
CONTROLLER="$BASE/bolide-user-lifecycle/bolide-user-lifecyclectl.sh"
INIT_UNIT="$BASE/bolide-user-lifecycle/bolide-user-lifecycle-init.service"
POLICY_PATH="$BASE/bolide-user-lifecycle/bolide-user-policy.path"
POLICY_UNIT="$BASE/bolide-user-lifecycle/bolide-user-policy.service"
RESTORE_UNIT="$BASE/bolide-user-lifecycle/bolide-user-restore.service"
WARM_UNIT="$BASE/bolide-user-lifecycle/bolide-user-warm.service"
RESTORE_SERVICE="$BASE/bolide-user-lifecycle/org.nemomobile.compositor.service"
grep -q '^PathExists=/run/bolide/user-lifecycle/transaction.request$' "$POLICY_PATH"
grep -q '^Unit=bolide-user-policy.service$' "$POLICY_PATH"
if grep -q '^After=' "$POLICY_PATH"; then
    echo "lifecycle path ordering cycles with paths.target" >&2
    exit 1
fi
if grep -q 'mce.service' "$INIT_UNIT"; then
    echo "lifecycle init still depends on MCE" >&2
    exit 1
fi
grep -q '^Wants=bolide-powerd.service$' "$INIT_UNIT"
grep -q '^After=.*bolide-powerd.service' "$INIT_UNIT"
grep -q '^TimeoutStartSec=480$' "$INIT_UNIT"
grep -q '^TimeoutStartSec=480$' "$RESTORE_UNIT"
for unit in "$POLICY_UNIT" "$RESTORE_UNIT"; do
    grep -q '^Wants=.*bolide-powerd.service' "$unit"
    grep -q '^After=.*bolide-powerd.service' "$unit"
done
grep -q 'ProfileManager.GetDisplayState' "$CONTROLLER"
grep -q 'ProfileManager.RequestDisplayState' "$CONTROLLER"
if grep -q 'com.nokia.mce.request.req_display_state_on\\|get_display_status' \
        "$CONTROLLER"; then
    echo "lifecycle bypasses powerd's display adapter" >&2
    exit 1
fi
grep -q '^TimeoutStartSec=480$' "$POLICY_UNIT"
grep -q '^SystemdService=bolide-user-restore.service$' "$RESTORE_SERVICE"
grep -q '^After=.*bolide-powerd.service' "$WARM_UNIT"
grep -q 'warm-week' "$WARM_UNIT"
# A failed or slow warm session must never stop suspend: nothing may hard-depend
# on the warm or init units, and the suspend helper only orders after them.
LAYER_ROOT="$BASE/../.."
hard_dep_files=$(timeout 30 find "$LAYER_ROOT" -type f \
    \( -name '*.service' -o -name '*.path' -o -name '*.target' \
    -o -name '*.timer' -o -name '*.socket' -o -name '*.conf' \) \
    -not -path '*/.git/*' -exec grep -lE \
    '^(Requires|Requisite|BindsTo|PartOf|Upholds)=.*bolide-user-(warm|lifecycle-init)\.service' \
    {} + || true)
if [ -n "$hard_dep_files" ]; then
    echo "hard dependency on warm/init unit: $hard_dep_files" >&2
    exit 1
fi
SUSPEND_UNIT="$LAYER_ROOT/recipes-bolide/bolide-power-config/bolide-power-config/suspend-helper.service"
grep -q '^Wants=.*bolide-user-lifecycle-init.service' "$SUSPEND_UNIT"
grep -q '^Wants=.*bolide-user-warm.service' "$SUSPEND_UNIT"
grep -q '^After=.*bolide-user-lifecycle-init.service.*bolide-user-warm.service' \
    "$SUSPEND_UNIT"
grep -q '^TimeoutStartSec=240$' "$WARM_UNIT"
grep -q 'BOLIDE_FLOCK_BIN:-/usr/bin/flock.util-linux' "$CONTROLLER"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-user-lifecycle.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

export TEST_ROOT="$TMP"
export BOLIDE_USER_STATE_DIR="$TMP/state"
export BOLIDE_USER_LEASE_DIR="$TMP/state/leases"
export BOLIDE_USER_REQUEST_FILE="$TMP/state/transaction.request"
export BOLIDE_USER_VAR_DIR="$TMP/var"
export BOLIDE_USER_CONFIG_FILE="$TMP/user-lifecycle.conf"
export BOLIDE_USER_RUNTIME_DIR="$TMP/run/user/1000"
export BOLIDE_SYSTEMCTL_BIN="$TMP/systemctl"
export BOLIDE_BUSCTL_BIN="$TMP/busctl"
export BOLIDE_TIMEOUT_BIN="$TMP/timeout"
export BOLIDE_BUSCTL_TIMEOUT_SECONDS=1
export BOLIDE_LOGINCTL_BIN="$TMP/loginctl"
export BOLIDE_DBUS_SEND_BIN="$TMP/dbus-send"
export BOLIDE_DATE_BIN="$TMP/date"
export BOLIDE_LOGGER_BIN=/bin/true
export BOLIDE_USER_MODE_MV_BIN="$TMP/mode-mv"
export BOLIDE_FLOCK_BIN="$TMP/flock"
export BOLIDE_USER_CONTROLLER_LOCK_WAIT=1

mkdir -p \
    "$BOLIDE_USER_STATE_DIR" \
    "$BOLIDE_USER_LEASE_DIR" \
    "$BOLIDE_USER_VAR_DIR" \
    "$BOLIDE_USER_RUNTIME_DIR"
printf 'inactive\n' > "$TMP/user.state"
printf 'no\n' > "$TMP/linger.state"
printf 'off\n' > "$TMP/display.state"

cat > "$BOLIDE_USER_CONFIG_FILE" <<'EOF'
BOLIDE_USER_NAME=ceres
BOLIDE_USER_UID=1000
BOLIDE_USER_RESTORE_SECONDS=2
BOLIDE_USER_RESTORE_RETRIES=1
BOLIDE_USER_REQUEST_MAX_AGE_SECONDS=60
BOLIDE_USER_STOP_GRACE_SECONDS=1
BOLIDE_USER_CANCEL_UI_SECONDS=1
BOLIDE_USER_DISPLAY_OFF_SECONDS=4
BOLIDE_USER_DISPLAY_OFF_RETRY_SECONDS=2
BOLIDE_USER_SHELL_SERVICE=bolide-shell.service
EOF

cat > "$BOLIDE_DATE_BIN" <<'EOF'
#!/bin/sh
[ "$1" = +%s ] || exit 1
echo 1700000000
EOF

cat > "$BOLIDE_USER_MODE_MV_BIN" <<'EOF'
#!/bin/sh
if [ "${TEST_MODE_MV_FAIL:-0}" -eq 1 ]; then
    exit 1
fi
exec /bin/mv "$@"
EOF

cat > "$BOLIDE_FLOCK_BIN" <<'EOF'
#!/bin/sh
if [ "${TEST_FLOCK_FAIL:-0}" -eq 1 ]; then
    exit 1
fi
exec /usr/bin/flock "$@"
EOF

cat > "$BOLIDE_LOGINCTL_BIN" <<'EOF'
#!/bin/sh
case "$1" in
    show-user)
        cat "$TEST_ROOT/linger.state"
        ;;
    enable-linger)
        if [ "${TEST_LINGER_ENABLE_FAIL:-0}" -eq 1 ]; then
            exit 1
        fi
        echo enable-linger >> "$TEST_ROOT/loginctl.log"
        echo yes > "$TEST_ROOT/linger.state"
        if [ "${TEST_LINGER_AUTO_START:-1}" -eq 1 ]; then
            echo active > "$TEST_ROOT/user.state"
            mkdir -p "$TEST_ROOT/run/user/1000"
            : > "$TEST_ROOT/run/user/1000/bus"
            : > "$TEST_ROOT/shell.active"
            : > "$TEST_ROOT/compositor.active"
        fi
        ;;
    disable-linger)
        echo disable-linger >> "$TEST_ROOT/loginctl.log"
        echo no > "$TEST_ROOT/linger.state"
        ;;
    *)
        exit 1
        ;;
esac
EOF

cat > "$BOLIDE_SYSTEMCTL_BIN" <<'EOF'
#!/bin/sh
case "${1:-}" in
    --user|--machine=*)
        echo transient-service-probe >> "$TEST_ROOT/systemctl.log"
        exit 1
        ;;
esac
command=$1
shift
unit=
for arg do unit=$arg; done

case "$command:$unit" in
    show:user@1000.service)
        if [ "${TEST_USER_RELOADING:-0}" -eq 1 ]; then
            sed 's/^active$/reloading/' "$TEST_ROOT/user.state"
        else
            cat "$TEST_ROOT/user.state"
        fi
        ;;
    is-active:user@1000.service)
        [ "$(cat "$TEST_ROOT/user.state")" = active ]
        ;;
    start:user@1000.service)
        echo start-user >> "$TEST_ROOT/systemctl.log"
        if [ "${TEST_START_FAIL:-0}" -eq 1 ]; then
            echo inactive > "$TEST_ROOT/user.state"
        else
            echo active > "$TEST_ROOT/user.state"
            mkdir -p "$TEST_ROOT/run/user/1000"
            : > "$TEST_ROOT/run/user/1000/bus"
            : > "$TEST_ROOT/shell.active"
            : > "$TEST_ROOT/compositor.active"
        fi
        if [ "${TEST_DISPLAY_ON_AFTER_WARM:-0}" -eq 1 ]; then
            echo on > "$TEST_ROOT/display.state"
        fi
        if [ "${TEST_CANCEL_AFTER_WARM:-0}" -eq 1 ]; then
            generation=$(sed -n 's/^generation=//p' \
                "$BOLIDE_USER_STATE_DIR/stop.lock")
            cat > "$BOLIDE_USER_STATE_DIR/stop.cancel" <<EOCANCEL
version=1
generation=$generation
reason=ui-after-warm
issued_unix=1700000000
EOCANCEL
            cat > "$BOLIDE_USER_LEASE_DIR/ui-after-warm.lease" <<'EOLEASE'
version=1
owner=display-input
kind=ui
active=1
expires_unix=1700000100
EOLEASE
        fi
        ;;
    restart:user@1000.service)
        echo restart-user >> "$TEST_ROOT/systemctl.log"
        if [ "${TEST_RESTART_FAIL:-0}" -eq 1 ]; then
            echo inactive > "$TEST_ROOT/user.state"
        else
            echo active > "$TEST_ROOT/user.state"
            mkdir -p "$TEST_ROOT/run/user/1000"
            : > "$TEST_ROOT/run/user/1000/bus"
            : > "$TEST_ROOT/shell.active"
            : > "$TEST_ROOT/compositor.active"
        fi
        ;;
    stop:user@1000.service)
        echo stop-user >> "$TEST_ROOT/systemctl.log"
        if [ ! -r "$BOLIDE_USER_VAR_DIR/stop-in-progress" ]; then
            echo stop-marker-missing >> "$TEST_ROOT/systemctl.log"
        fi
        if [ ! -r "$BOLIDE_USER_STATE_DIR/timed-loss.expected" ] ||
            ! grep -q '^phase=stopping$' \
                "$BOLIDE_USER_STATE_DIR/timed-loss.expected" ||
            ! grep -q '^applied=stopping$' \
                "$BOLIDE_USER_STATE_DIR/timed-loss.expected" ||
            ! grep -q '^alarm_generation=alarm-generation-42$' \
                "$BOLIDE_USER_STATE_DIR/timed-loss.expected"; then
            echo timed-stopping-marker-invalid >> "$TEST_ROOT/systemctl.log"
        fi
        if [ "${TEST_STOP_FAIL:-0}" -eq 1 ]; then
            echo active > "$TEST_ROOT/user.state"
        else
            echo inactive > "$TEST_ROOT/user.state"
            rm -f "$TEST_ROOT/run/user/1000/bus" "$TEST_ROOT/shell.active" "$TEST_ROOT/compositor.active"
            if [ "${TEST_DISPLAY_ON_AFTER_STOP:-0}" -eq 1 ]; then
                echo on > "$TEST_ROOT/display.state"
            fi
        fi
        if [ "${TEST_CANCEL_AFTER_STOP:-0}" -eq 1 ]; then
            generation=$(sed -n 's/^generation=//p' \
                "$BOLIDE_USER_STATE_DIR/stop.lock")
            cat > "$BOLIDE_USER_STATE_DIR/stop.cancel" <<EOCANCEL
version=1
generation=$generation
reason=alarm-after-stop
issued_unix=1700000000
EOCANCEL
            cat > "$BOLIDE_USER_LEASE_DIR/alarm-after-stop.lease" <<'EOLEASE'
version=1
owner=alarm-presenter
kind=alarm
active=1
expires_unix=1700000100
EOLEASE
        fi
        ;;
    start:android-tools-adbd.service)
        echo start-adbd >> "$TEST_ROOT/systemctl.log"
        ;;
    *) exit 0 ;;
esac
EOF

cat > "$BOLIDE_BUSCTL_BIN" <<'EOF'
#!/bin/sh
[ "$1" = "--address=unix:path=$TEST_ROOT/run/user/1000/bus" ] || exit 1
[ "$2" = --user ] || exit 1
command=$3
shift 3

if [ "${TEST_BUSCTL_HANG_ON:-}" = "$command" ]; then
    marker="$TEST_ROOT/busctl-hang-$command"
    if [ ! -e "$marker" ]; then
        : > "$marker"
        echo "busctl-hang:$command" >> "$TEST_ROOT/systemctl.log"
        sleep 30
    fi
fi

case "$command" in
    call)
        [ "$1" = org.freedesktop.systemd1 ] &&
            [ "$2" = /org/freedesktop/systemd1 ] &&
            [ "$3" = org.freedesktop.systemd1.Manager ] &&
            [ "$4" = GetUnit ] &&
            [ "$5" = s ] &&
            [ "$6" = bolide-shell.service ] || exit 1
        [ -e "$TEST_ROOT/run/user/1000/bus" ] || exit 1
        echo 'o "/org/freedesktop/systemd1/unit/bolide_2dshell_2eservice"'
        ;;
    get-property)
        [ "$1" = org.freedesktop.systemd1 ] &&
            [ "$2" = /org/freedesktop/systemd1/unit/bolide_2dshell_2eservice ] &&
            [ "$3" = org.freedesktop.systemd1.Unit ] &&
            [ "$4" = ActiveState ] || exit 1
        count=0
        if [ -r "$TEST_ROOT/busctl.probe-count" ]; then
            count=$(cat "$TEST_ROOT/busctl.probe-count")
        fi
        count=$((count + 1))
        printf '%s\n' "$count" > "$TEST_ROOT/busctl.probe-count"
        if [ "$count" -le "${TEST_BUSCTL_INACTIVE_PROBES:-0}" ] ||
            [ ! -f "$TEST_ROOT/shell.active" ]; then
            echo busctl-shell-state:inactive >> "$TEST_ROOT/systemctl.log"
            echo 's "inactive"'
            exit 0
        fi
        echo busctl-shell-state:active >> "$TEST_ROOT/systemctl.log"
        echo 's "active"'
        ;;
    *) exit 1 ;;
esac
EOF

cat > "$BOLIDE_TIMEOUT_BIN" <<'EOF'
#!/bin/sh
[ "$1" = --signal=TERM ] || exit 1
[ "$2" = --kill-after=1 ] || exit 1
[ "$3" = 1s ] || exit 1
[ "$4" = "$BOLIDE_BUSCTL_BIN" ] || exit 1
[ "$5" = "--address=unix:path=$TEST_ROOT/run/user/1000/bus" ] || exit 1
[ "$6" = --user ] || exit 1
case "$7" in
    call|get-property)
        echo "busctl-timeout:$7" >> "$TEST_ROOT/systemctl.log"
        ;;
    *) exit 1 ;;
esac
exec /usr/bin/timeout "$@"
EOF

cat > "$BOLIDE_DBUS_SEND_BIN" <<'EOF'
#!/bin/sh
case "$*" in
    *NameHasOwner*org.nemomobile.compositor*)
        if [ -f "$TEST_ROOT/compositor.active" ]; then
            echo 'boolean true'
            exit 0
        fi
        echo 'boolean false'
        ;;
    *GetDisplayState*)
        extra=
        if [ -n "${TEST_LAST_PHYSICAL_OFF_MS:-}" ]; then
            extra=",\"last_physical_off_unix_ms\":$TEST_LAST_PHYSICAL_OFF_MS"
        fi
        if [ "${TEST_DISPLAY_READBACK_OFF:-0}" -eq 0 ] &&
            [ "$(cat "$TEST_ROOT/display.state")" = on ]; then
            printf '%s\n' \
                "string \"{\"state_status\":\"applied\",\"display_on\":true$extra}\""
        else
            printf '%s\n' \
                "string \"{\"state_status\":\"applied\",\"display_on\":false$extra}\""
        fi
        ;;
    *RequestDisplayState*)
        off_request=0
        case "$*" in
            *boolean:false*)
                echo request >> "$TEST_ROOT/display-off-requests"
                off_request=$(wc -l < "$TEST_ROOT/display-off-requests")
                ;;
        esac
        [ "${TEST_DISPLAY_REQUEST_FAIL:-0}" -eq 0 ] || exit 1
        if [ "$off_request" -gt 0 ]; then
            # Powerd not ready yet: the first N requests fail with no effect.
            [ "$off_request" -gt "${TEST_DISPLAY_REQUEST_FAIL_BEFORE:-0}" ] ||
                exit 1
            # Reply times out, but powerd blanks the panel anyway.
            if [ "${TEST_DISPLAY_REQUEST_TIMEOUT_BUT_OFF:-0}" -eq 1 ]; then
                echo off > "$TEST_ROOT/display.state"
                exit 1
            fi
        fi
        case "$*" in
            *boolean:false*)
                echo off > "$TEST_ROOT/display.state"
                echo display-off >> "$TEST_ROOT/systemctl.log"
                ;;
            *)
                echo on > "$TEST_ROOT/display.state"
                echo display-on >> "$TEST_ROOT/systemctl.log"
                ;;
        esac
        ;;
esac
EOF

chmod +x "$BOLIDE_DATE_BIN" "$BOLIDE_USER_MODE_MV_BIN" "$BOLIDE_LOGINCTL_BIN" \
    "$BOLIDE_SYSTEMCTL_BIN" "$BOLIDE_BUSCTL_BIN" "$BOLIDE_DBUS_SEND_BIN" \
    "$BOLIDE_TIMEOUT_BIN" "$BOLIDE_FLOCK_BIN"

write_week_request()
{
    cat > "$BOLIDE_USER_REQUEST_FILE" <<'EOF'
version=1
operation=week-idle
profile=week
issued_unix=1700000000
expires_unix=1700000100
display=off
ui=idle
workout=idle
sync=idle
audio=idle
alarm=idle
communication=idle
settings=idle
pairing=idle
EOF
    printf 'off\n' > "$TMP/display.state"
}

write_compat_request()
{
    cat > "$BOLIDE_USER_REQUEST_FILE" <<'EOF'
version=1
operation=compat
profile=compat
issued_unix=1700000000
expires_unix=1700000100
EOF
}

assert_file()
{
    file=$1
    expected=$2
    [ "$(cat "$file")" = "$expected" ] || {
        echo "unexpected $file: $(cat "$file" 2>/dev/null || true)" >&2
        exit 1
    }
}

assert_absent()
{
    if [ -e "$1" ]; then
        echo "unexpected $1" >&2
        exit 1
    fi
}

# A mutating command never proceeds unlocked.
if TEST_FLOCK_FAIL=1 sh "$CONTROLLER" initialize; then
    echo "lifecycle initialized without controller flock" >&2
    exit 1
fi
assert_absent "$TMP/var/mode"
assert_file "$TMP/user.state" inactive

(
    exec 8> "$BOLIDE_USER_STATE_DIR/controller.lock"
    /usr/bin/flock -x 8
    : > "$TMP/holder.ready"
    sleep 2
) &
holder_pid=$!
waited=0
while [ ! -e "$TMP/holder.ready" ] && [ "$waited" -lt 20 ]; do
    sleep 0.05
    waited=$((waited + 1))
done
[ -e "$TMP/holder.ready" ] || {
    echo "controller lock holder did not start" >&2
    exit 1
}
sh "$CONTROLLER" status >/dev/null
if sh "$CONTROLLER" initialize; then
    echo "lifecycle initialized while controller lock was held" >&2
    exit 1
fi
assert_absent "$TMP/var/mode"
assert_file "$TMP/user.state" inactive
wait "$holder_pid"

# A missing external timeout never permits an unbounded direct bus probe.
: > "$TMP/systemctl.log"
if /usr/bin/timeout --signal=TERM --kill-after=1 8s \
    env BOLIDE_TIMEOUT_BIN="$TMP/missing-timeout" \
    sh "$CONTROLLER" initialize; then
    echo "lifecycle initialized without an external busctl timeout" >&2
    exit 1
fi
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
grep -q '^start-adbd$' "$TMP/systemctl.log"
if grep -q '^busctl-' "$TMP/systemctl.log"; then
    echo "direct busctl probe ran without external timeout" >&2
    exit 1
fi
rm -f "$BOLIDE_USER_VAR_DIR/mode" "$BOLIDE_USER_STATE_DIR/timed-loss.expected" \
    "$BOLIDE_USER_STATE_DIR/stop.lock" "$BOLIDE_USER_STATE_DIR/stop.cancel" \
    "$BOLIDE_USER_VAR_DIR/stop-in-progress"
echo inactive > "$TMP/user.state"
echo no > "$TMP/linger.state"
echo off > "$TMP/display.state"
rm -f "$TMP/run/user/1000/bus" "$TMP/shell.active" "$TMP/compositor.active"
: > "$TMP/systemctl.log"

# First boot remains compatibility: linger and user manager start normally.
rm -f "$TMP/busctl.probe-count"
if ! /usr/bin/timeout --signal=TERM --kill-after=1 8s \
    env TEST_BUSCTL_HANG_ON=call TEST_BUSCTL_INACTIVE_PROBES=1 \
    sh "$CONTROLLER" initialize; then
    echo "compat initialization did not recover from bounded GetUnit hang" >&2
    exit 1
fi
assert_file "$TMP/linger.state" yes
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" compat
assert_file "$TMP/state/mode" compat
assert_file "$TMP/display.state" on
display_on_count=$(grep -c '^display-on$' "$TMP/systemctl.log" || true)
[ "$display_on_count" -eq 1 ] || {
    echo "boot initialization did not arm the display inactivity once" >&2
    exit 1
}
grep -q '^busctl-hang:call$' "$TMP/systemctl.log"
grep -q '^busctl-timeout:call$' "$TMP/systemctl.log"
busctl_probe_count=$(grep -c '^busctl-shell-state:' \
    "$TMP/systemctl.log" || true)
[ "$busctl_probe_count" -eq 2 ] || {
    echo "compat initialization did not wait for the direct user bus state" >&2
    exit 1
}
grep -q '^busctl-shell-state:inactive$' "$TMP/systemctl.log"
grep -q '^busctl-shell-state:active$' "$TMP/systemctl.log"
if grep -q '^transient-service-probe$' "$TMP/systemctl.log"; then
    echo "compat initialization allocated a transient systemd service" >&2
    exit 1
fi

# Missing producer-owned alarm generation vetoes before user stop.
write_week_request
if sh "$CONTROLLER" consume-request; then
    echo "missing alarm generation unexpectedly allowed Week" >&2
    exit 1
fi
grep -q 'alarm generation invalid or missing' "$BOLIDE_USER_STATE_DIR/reason"

# Explicit Week transaction with no active lease stops the user manager.
printf 'alarm-generation-42\n' > "$BOLIDE_USER_STATE_DIR/alarm.generation"
printf 'alarm-generation-42\n' > "$BOLIDE_USER_VAR_DIR/alarm.generation"
write_week_request
sh "$CONTROLLER" consume-request
assert_file "$TMP/linger.state" yes
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" week
assert_file "$BOLIDE_USER_STATE_DIR/applied" off
assert_file "$BOLIDE_USER_STATE_DIR/alarm.generation" alarm-generation-42
grep -q '^mode=week$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
grep -q '^phase=committed$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
grep -q '^applied=off$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
grep -q '^alarm_generation=alarm-generation-42$' \
    "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
sh "$CONTROLLER" timed-loss-expected
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"
assert_absent "$BOLIDE_USER_STATE_DIR/stop.lock"
assert_file "$TMP/display.state" off

# A completed Week boot keeps the user stack resident and display-off. Cold
# process startup happens while the warm lock suppresses MCE's synthetic on.
echo inactive > "$TMP/user.state"
rm -f "$TMP/run/user/1000/bus" "$TMP/shell.active" "$TMP/compositor.active"
sh "$CONTROLLER" warm-week
assert_file "$TMP/user.state" active
assert_file "$TMP/linger.state" yes
assert_file "$TMP/display.state" off
assert_file "$BOLIDE_USER_STATE_DIR/applied" off
assert_absent "$BOLIDE_USER_STATE_DIR/warmup.lock"
assert_file "$TMP/var/mode" week

# Cold boot with USB: powerd may not answer the first display-off requests.
# Warm retries within a bounded budget instead of failing display-off-failed.
display_off_requests()
{
    if [ -f "$TMP/display-off-requests" ]; then
        wc -l < "$TMP/display-off-requests" | tr -d ' '
    else
        echo 0
    fi
}

cold_warm_boot()
{
    echo inactive > "$TMP/user.state"
    rm -f "$TMP/run/user/1000/bus" "$TMP/shell.active" \
        "$TMP/compositor.active" "$TMP/display-off-requests"
    echo "$1" > "$TMP/display.state"
}

# Fast path: powerd already reports display-off, so no request and no retry.
cold_warm_boot off
sh "$CONTROLLER" warm-week
[ "$(display_off_requests)" -eq 0 ]
assert_file "$BOLIDE_USER_STATE_DIR/applied" off

# Early requests fail, a later retry succeeds.
cold_warm_boot on
TEST_DISPLAY_REQUEST_FAIL_BEFORE=1 sh "$CONTROLLER" warm-week
[ "$(display_off_requests)" -eq 2 ]
assert_file "$TMP/display.state" off
assert_file "$BOLIDE_USER_STATE_DIR/applied" off
assert_absent "$BOLIDE_USER_STATE_DIR/warmup.lock"

# The request reply times out but powerd blanks anyway: warm still succeeds.
cold_warm_boot on
TEST_DISPLAY_REQUEST_TIMEOUT_BUT_OFF=1 sh "$CONTROLLER" warm-week
[ "$(display_off_requests)" -eq 1 ]
assert_file "$BOLIDE_USER_STATE_DIR/applied" off
assert_absent "$BOLIDE_USER_STATE_DIR/warmup.lock"

# Powerd never turns the display off: the retry window is bounded, the warm
# lock is dropped, and warm-week reports failure without touching the mode.
cold_warm_boot on
set +e
/usr/bin/timeout 30 env TEST_DISPLAY_REQUEST_FAIL=1 \
    sh "$CONTROLLER" warm-week
warm_status=$?
set -e
if [ "$warm_status" -eq 0 ] || [ "$warm_status" -eq 124 ]; then
    echo "exhausted display-off retries gave status $warm_status" >&2
    exit 1
fi
[ "$(display_off_requests)" -eq 2 ]
assert_absent "$BOLIDE_USER_STATE_DIR/warmup.lock"
assert_file "$TMP/var/mode" week
assert_file "$TMP/user.state" active
rm -f "$TMP/display-off-requests"
echo off > "$TMP/display.state"

# Wake restoration starts user manager/compositor without re-enabling linger.
rm -f "$TMP/busctl.probe-count"
busctl_probe_count=$(grep -c '^busctl-shell-state:' \
    "$TMP/systemctl.log" || true)
if ! /usr/bin/timeout --signal=TERM --kill-after=1 8s \
    env TEST_BUSCTL_HANG_ON=get-property TEST_BUSCTL_INACTIVE_PROBES=1 \
    sh "$CONTROLLER" restore; then
    echo "wake restoration did not recover from bounded ActiveState hang" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
assert_file "$TMP/linger.state" yes
assert_file "$TMP/var/mode" compat
assert_file "$BOLIDE_USER_STATE_DIR/applied" on
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
if sh "$CONTROLLER" timed-loss-expected; then
    echo "timed loss remained expected after user restoration" >&2
    exit 1
fi
assert_file "$BOLIDE_USER_STATE_DIR/alarm.generation" alarm-generation-42
assert_file "$TMP/display.state" on
assert_file "$TMP/var/alarm.generation" alarm-generation-42
grep -q display-on "$TMP/systemctl.log"
grep -q '^busctl-hang:get-property$' "$TMP/systemctl.log"
grep -q '^busctl-timeout:get-property$' "$TMP/systemctl.log"
new_busctl_probe_count=$(grep -c '^busctl-shell-state:' \
    "$TMP/systemctl.log" || true)
[ "$new_busctl_probe_count" -eq $((busctl_probe_count + 2)) ] || {
    echo "wake restoration did not wait for direct user bus active state" >&2
    exit 1
}
if grep -q '^transient-service-probe$' "$TMP/systemctl.log"; then
    echo "wake restoration allocated a transient systemd service" >&2
    exit 1
fi

# A completed Week wake durably invalidates Week-off boot evidence. Clearing
# /run then boots compatibility and starts the user instead of trusting the old
# durable alarm token.
rm -f "$BOLIDE_USER_STATE_DIR/alarm.generation" \
    "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
echo inactive > "$TMP/user.state"
rm -f "$TMP/run/user/1000/bus" "$TMP/shell.active" "$TMP/compositor.active"
sh "$CONTROLLER" initialize
assert_file "$TMP/var/mode" compat
assert_file "$TMP/user.state" active
assert_file "$BOLIDE_USER_STATE_DIR/applied" on
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
assert_file "$TMP/var/alarm.generation" alarm-generation-42

# If the durable wake-mode replacement fails, restore must not start user@1000.
cp "$TMP/var/alarm.generation" "$BOLIDE_USER_STATE_DIR/alarm.generation"
write_week_request
sh "$CONTROLLER" consume-request
assert_file "$TMP/var/mode" week
assert_file "$TMP/user.state" active
start_count=$(grep -c '^start-user$' "$TMP/systemctl.log" || true)
linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
if TEST_MODE_MV_FAIL=1 sh "$CONTROLLER" restore; then
    echo "failed durable wake transition unexpectedly restored the user" >&2
    exit 1
fi
new_start_count=$(grep -c '^start-user$' "$TMP/systemctl.log" || true)
[ "$new_start_count" -eq "$start_count" ] || {
    echo "user manager started without a durable compat wake transition" >&2
    exit 1
}
new_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
[ "$new_linger_count" -eq "$linger_count" ] || {
    echo "unsafe Week wake enabled linger" >&2
    exit 1
}
assert_file "$TMP/var/mode" week
assert_file "$TMP/state/mode" compat-emergency
assert_file "$TMP/user.state" inactive
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
grep -q '^phase=committed$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
assert_file "$TMP/var/alarm.generation" alarm-generation-42

# Recover once persistence is available again; only now may the user start.
sh "$CONTROLLER" restore
assert_file "$TMP/var/mode" compat
assert_file "$TMP/user.state" active
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"

# A compat request cannot turn a committed Week stop into a wake unless the
# durable mode transition succeeds first.
cp "$TMP/var/alarm.generation" "$BOLIDE_USER_STATE_DIR/alarm.generation"
write_week_request
sh "$CONTROLLER" consume-request
write_compat_request
compat_start_count=$(grep -c '^start-user$' "$TMP/systemctl.log" || true)
compat_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
if TEST_MODE_MV_FAIL=1 sh "$CONTROLLER" consume-request; then
    echo "compat request with failed durable mode write succeeded" >&2
    exit 1
fi
new_compat_start_count=$(grep -c '^start-user$' "$TMP/systemctl.log" || true)
[ "$new_compat_start_count" -eq "$compat_start_count" ] || {
    echo "compat request started user before durable mode persistence" >&2
    exit 1
}
new_compat_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
[ "$new_compat_linger_count" -eq "$compat_linger_count" ] || {
    echo "failed compat request enabled linger" >&2
    exit 1
}
assert_file "$TMP/var/mode" week
assert_file "$TMP/user.state" inactive
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
grep -q '^phase=committed$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
sh "$CONTROLLER" restore
assert_file "$TMP/var/mode" compat
assert_file "$TMP/user.state" active

# Emergency restart must not run after its durable compat-emergency write fails.
echo compat > "$TMP/var/mode"
echo inactive > "$TMP/user.state"
restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
emergency_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
if TEST_START_FAIL=1 TEST_MODE_MV_FAIL=1 sh "$CONTROLLER" restore; then
    echo "emergency mode write failure unexpectedly restored the user" >&2
    exit 1
fi
new_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
[ "$new_restart_count" -eq "$restart_count" ] || {
    echo "emergency restart ran without a durable compatibility mode" >&2
    exit 1
}
new_emergency_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
[ "$new_emergency_linger_count" -eq $((emergency_linger_count + 1)) ] || {
    echo "emergency fallback retried linger after durable-mode write failure" >&2
    exit 1
}
assert_file "$TMP/var/mode" compat
assert_file "$TMP/user.state" inactive
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted

# Unknown persisted state also fails closed before enable/start.
echo unknown > "$TMP/var/mode"
echo inactive > "$TMP/user.state"
unknown_start_count=$(grep -c '^start-user$' "$TMP/systemctl.log" || true)
unknown_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
if TEST_MODE_MV_FAIL=1 sh "$CONTROLLER" restore; then
    echo "unknown durable mode unexpectedly reached user start" >&2
    exit 1
fi
new_unknown_start_count=$(grep -c '^start-user$' "$TMP/systemctl.log" || true)
[ "$new_unknown_start_count" -eq "$unknown_start_count" ]
new_unknown_linger_count=$(grep -c '^enable-linger$' "$TMP/loginctl.log" || true)
[ "$new_unknown_linger_count" -eq "$unknown_linger_count" ] || {
    echo "unknown durable mode enabled linger" >&2
    exit 1
}
assert_file "$TMP/var/mode" unknown
assert_file "$TMP/user.state" inactive
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted

# Restore a safe durable state for the remaining branch tests.
echo compat > "$TMP/var/mode"
sh "$CONTROLLER" restore
assert_file "$TMP/user.state" active

# Background compatibility does not wake or restart a healthy warm shell.
echo off > "$TMP/display.state"
write_compat_request
printf 'display=preserve\n' >> "$BOLIDE_USER_REQUEST_FILE"
preserve_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
preserve_display_count=$(grep -c '^display-on$' "$TMP/systemctl.log" || true)
TEST_DISPLAY_REQUEST_FAIL=1 sh "$CONTROLLER" consume-request
assert_file "$TMP/display.state" off
assert_file "$TMP/user.state" active
assert_file "$TMP/state/reason" compat-request-applied-display-preserved
[ "$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)" -eq "$preserve_restart_count" ]
[ "$(grep -c '^display-on$' "$TMP/systemctl.log" || true)" -eq "$preserve_display_count" ]

write_compat_request
printf 'display=off\n' >> "$BOLIDE_USER_REQUEST_FILE"
if sh "$CONTROLLER" consume-request; then
    echo "invalid compat display policy was accepted" >&2
    exit 1
fi
assert_file "$TMP/display.state" off
[ "$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)" -eq "$preserve_restart_count" ]
write_compat_request
sh "$CONTROLLER" consume-request
assert_file "$TMP/display.state" on

for display_failure in TEST_DISPLAY_REQUEST_FAIL TEST_DISPLAY_READBACK_OFF; do
    echo off > "$TMP/display.state"
    write_compat_request
    display_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
    if env "$display_failure=1" sh "$CONTROLLER" consume-request; then
        echo "failed compatibility display restoration was accepted" >&2
        exit 1
    fi
    assert_file "$TMP/user.state" active
    assert_file "$TMP/var/mode" compat
    assert_file "$TMP/state/applied" faulted
    assert_file "$TMP/state/reason" \
        "compat request display restore failed; user UI retained"
    [ "$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)" -eq "$display_restart_count" ]
done
write_compat_request
sh "$CONTROLLER" consume-request
assert_file "$TMP/display.state" on

# A display=on compat request issued before a physical key-off is stale: the
# user session still starts but the panel must stay dark.
echo off > "$TMP/display.state"
write_compat_request
stale_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
stale_display_count=$(grep -c '^display-on$' "$TMP/systemctl.log" || true)
TEST_LAST_PHYSICAL_OFF_MS=1700000000500 sh "$CONTROLLER" consume-request
assert_file "$TMP/display.state" off
assert_file "$TMP/user.state" active
assert_file "$TMP/state/applied" unchanged
assert_file "$TMP/state/reason" compat-request-applied-display-superseded
[ "$(grep -c '^display-on$' "$TMP/systemctl.log" || true)" -eq "$stale_display_count" ]
[ "$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)" -eq "$stale_restart_count" ]
[ -e "$BOLIDE_USER_STATE_DIR/last-compat.request" ]

# A key-off before the request, no key-off yet, an unknown value or an older
# powerd without the field all keep the display restore.
for last_off in 1699999999999 0 null ""; do
    echo off > "$TMP/display.state"
    write_compat_request
    TEST_LAST_PHYSICAL_OFF_MS=$last_off sh "$CONTROLLER" consume-request
    assert_file "$TMP/display.state" on
    assert_file "$TMP/state/applied" on
    assert_file "$TMP/state/reason" compat-request-applied
done

# The stale check never applies to a display=preserve request.
echo off > "$TMP/display.state"
write_compat_request
printf 'display=preserve\n' >> "$BOLIDE_USER_REQUEST_FILE"
TEST_LAST_PHYSICAL_OFF_MS=1700000000500 sh "$CONTROLLER" consume-request
assert_file "$TMP/display.state" off
assert_file "$TMP/state/reason" compat-request-applied-display-preserved
write_compat_request
sh "$CONTROLLER" consume-request
assert_file "$TMP/display.state" on

# Active alarm/pairing/workout lease blocks a Week stop.
cat > "$BOLIDE_USER_LEASE_DIR/alarm-test.lease" <<'EOF'
version=1
owner=alarm-presenter
kind=alarm
active=1
expires_unix=1700000100
EOF
write_week_request
# A refusal is a normal answer: 75, which the unit counts as success.
status=0; sh "$CONTROLLER" consume-request || status=$?
if [ "$status" -ne 75 ]; then
    echo "active alarm lease was not a veto (exit $status)" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
grep -q 'alarm:alarm-presenter' "$BOLIDE_USER_STATE_DIR/reason"

# Being unable to write the stop marker is a failure, not a refusal.
rm -f "$BOLIDE_USER_LEASE_DIR/alarm-test.lease"
write_week_request
chmod a-w "$TMP/var"
status=0; sh "$CONTROLLER" consume-request 2>/dev/null || status=$?
chmod u+w "$TMP/var"
if [ "$status" -ne 1 ]; then
    echo "missing stop marker was not reported (exit $status)" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
grep -q 'crash marker unavailable' "$BOLIDE_USER_STATE_DIR/reason"

# Malformed/unknown lease state is also a veto.
cat > "$BOLIDE_USER_LEASE_DIR/alarm-test.lease" <<'EOF'
version=1
owner=alarm-presenter
kind=alarm
active=unknown
expires_unix=1700000100
EOF
write_week_request
if sh "$CONTROLLER" consume-request; then
    echo "malformed active state was not a veto" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
grep -q 'invalid:' "$BOLIDE_USER_STATE_DIR/reason"

# Initial restore failure retries and falls back to compatibility emergency.
echo inactive > "$TMP/user.state"
rm -f "$TMP/shell.active" "$TMP/compositor.active"
if ! TEST_START_FAIL=1 sh "$CONTROLLER" restore; then
    echo "emergency retry did not restore the user manager" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" compat-emergency
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
grep -q restart-user "$TMP/systemctl.log"

# A warm-session start failure rolls back to compatibility.
rm -f "$BOLIDE_USER_LEASE_DIR/alarm-test.lease"
echo active > "$TMP/user.state"
write_week_request
status=0; TEST_START_FAIL=1 sh "$CONTROLLER" consume-request || status=$?
if [ "$status" -ne 1 ]; then
    echo "failed warm user session was not reported (exit $status)" >&2
    exit 1
fi
assert_file "$TMP/linger.state" yes
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" compat-emergency
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"

# A producer can cancel the transaction during the shared lock/grace window.
rm -f "$BOLIDE_USER_LEASE_DIR/alarm-test.lease"
echo active > "$TMP/user.state"
write_week_request
stop_count=$(grep -c '^stop-user$' "$TMP/systemctl.log" || true)
sh "$CONTROLLER" consume-request > "$TMP/cancel-before-stop.log" 2>&1 &
consumer_pid=$!
waited=0
while [ ! -e "$BOLIDE_USER_STATE_DIR/stop.lock" ] && [ "$waited" -lt 50 ]; do
    sleep 0.05
    waited=$((waited + 1))
done
[ -r "$BOLIDE_USER_STATE_DIR/stop.lock" ] || {
    echo "consumer did not publish stop.lock" >&2
    exit 1
}
generation=$(sed -n 's/^generation=//p' \
    "$BOLIDE_USER_STATE_DIR/stop.lock")
cat > "$BOLIDE_USER_STATE_DIR/stop.cancel" <<EOCANCEL
version=1
generation=$generation
reason=alarm-demand
issued_unix=1700000000
EOCANCEL
cat > "$BOLIDE_USER_LEASE_DIR/alarm-cancel.lease" <<'EOF'
version=1
owner=alarm-presenter
kind=alarm
active=1
expires_unix=1700000100
EOF
status=0; wait "$consumer_pid" || status=$?
if [ "$status" -ne 75 ]; then
    echo "producer cancellation did not veto the stop (exit $status)" >&2
    exit 1
fi
new_stop_count=$(grep -c '^stop-user$' "$TMP/systemctl.log" || true)
[ "$new_stop_count" -eq "$stop_count" ] ||
    {
        echo "cancelled consumer stopped the user manager" >&2
        exit 1
    }
assert_file "$TMP/user.state" active
assert_absent "$BOLIDE_USER_STATE_DIR/stop.lock"
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"
rm -f "$BOLIDE_USER_LEASE_DIR/alarm-cancel.lease" \
    "$BOLIDE_USER_STATE_DIR/stop.cancel"

# A pre-stop cancellation must recover the UI when the manager disappeared
# while the producer re-evaluated its demand.
rm -f "$BOLIDE_USER_LEASE_DIR/alarm-test.lease"
echo active > "$TMP/user.state"
: > "$TMP/run/user/1000/bus"
: > "$TMP/shell.active"
: > "$TMP/compositor.active"
write_week_request
restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
sh "$CONTROLLER" consume-request > "$TMP/cancel-missing-user.log" 2>&1 &
consumer_pid=$!
waited=0
while [ ! -e "$BOLIDE_USER_STATE_DIR/stop.lock" ] && [ "$waited" -lt 50 ]; do
    sleep 0.05
    waited=$((waited + 1))
done
[ -r "$BOLIDE_USER_STATE_DIR/stop.lock" ] || {
    echo "consumer did not publish stop.lock for missing-user cancel" >&2
    exit 1
}
generation=$(sed -n 's/^generation=//p' \
    "$BOLIDE_USER_STATE_DIR/stop.lock")
echo inactive > "$TMP/user.state"
rm -f "$TMP/run/user/1000/bus" "$TMP/shell.active" "$TMP/compositor.active"
cat > "$BOLIDE_USER_STATE_DIR/stop.cancel" <<EOCANCEL
version=1
generation=$generation
reason=ui-demand
issued_unix=1700000000
EOCANCEL
cat > "$BOLIDE_USER_LEASE_DIR/ui-cancel.lease" <<'EOF'
version=1
owner=display-input
kind=ui
active=1
expires_unix=1700000100
EOF
if wait "$consumer_pid"; then
    echo "missing-user cancellation unexpectedly committed Week" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" compat-emergency
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
new_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
[ "$new_restart_count" -gt "$restart_count" ] ||
    {
        echo "pre-stop cancellation did not restore the missing user UI" >&2
        exit 1
    }
assert_absent "$BOLIDE_USER_STATE_DIR/stop.lock"
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"
rm -f "$BOLIDE_USER_LEASE_DIR/ui-cancel.lease" \
    "$BOLIDE_USER_STATE_DIR/stop.cancel"

# A cancel published after the warm shell check must keep the healthy session:
# restarting it would kill the shell the user just woke the watch to use.
echo compat > "$TMP/var/mode"
write_week_request
restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
status=0
TEST_CANCEL_AFTER_WARM=1 sh "$CONTROLLER" consume-request || status=$?
if [ "$status" -ne 75 ]; then
    echo "post-warm cancellation was not a veto (exit $status)" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" compat
assert_file "$BOLIDE_USER_STATE_DIR/applied" on
new_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
[ "$new_restart_count" -eq "$restart_count" ] ||
    {
        echo "post-warm cancellation restarted a healthy user session" >&2
        exit 1
    }
assert_absent "$BOLIDE_USER_STATE_DIR/stop.lock"
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
rm -f "$BOLIDE_USER_LEASE_DIR/ui-after-warm.lease" \
    "$BOLIDE_USER_STATE_DIR/stop.cancel"

# A user waking the display during the transaction, so powerd refuses to turn
# it off again, also keeps the healthy session.
echo compat > "$TMP/var/mode"
write_week_request
restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
status=0
TEST_DISPLAY_ON_AFTER_WARM=1 TEST_DISPLAY_REQUEST_FAIL=1 \
    sh "$CONTROLLER" consume-request || status=$?
if [ "$status" -ne 75 ]; then
    echo "a woken display was not a veto (exit $status)" >&2
    exit 1
fi
assert_file "$TMP/user.state" active
assert_file "$TMP/var/mode" compat
assert_file "$BOLIDE_USER_STATE_DIR/applied" on
new_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
[ "$new_restart_count" -eq "$restart_count" ] ||
    {
        echo "display-on during warm restarted a healthy user session" >&2
        exit 1
    }
assert_absent "$BOLIDE_USER_STATE_DIR/stop.lock"
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"
echo off > "$TMP/display.state"

# A user manager that is rereading its unit files is running: the transaction
# completes and the session is not restarted.
echo compat > "$TMP/var/mode"
write_week_request
restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
TEST_USER_RELOADING=1 sh "$CONTROLLER" consume-request
assert_file "$TMP/var/mode" week
new_restart_count=$(grep -c '^restart-user$' "$TMP/systemctl.log" || true)
[ "$new_restart_count" -eq "$restart_count" ] ||
    {
        echo "a reloading user manager was restarted" >&2
        exit 1
    }
echo compat > "$TMP/var/mode"
rm -f "$BOLIDE_USER_STATE_DIR/timed-loss.expected"

# A fully exhausted retry budget reaches emergency ADB/display fallback before
# the systemd stop timeout can terminate the transaction.
echo inactive > "$TMP/user.state"
rm -f "$TMP/shell.active" "$TMP/compositor.active"
echo off > "$TMP/display.state"
if TEST_START_FAIL=1 TEST_RESTART_FAIL=1 sh "$CONTROLLER" restore; then
    echo "exhausted restore retries unexpectedly reported clean recovery" >&2
    exit 1
fi
grep -q start-adbd "$TMP/systemctl.log"
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
rm -f "$BOLIDE_USER_LEASE_DIR/alarm-after-stop.lease" \
    "$BOLIDE_USER_LEASE_DIR/ui-after-warm.lease" \
    "$BOLIDE_USER_STATE_DIR/stop.cancel"

# A valid-digit but overflowing lease expiry is malformed before arithmetic.
cat > "$BOLIDE_USER_LEASE_DIR/overflow.lease" <<'EOF'
version=1
owner=alarm-presenter
kind=alarm
active=1
expires_unix=999999999999999999999
EOF
echo compat > "$TMP/var/mode"
write_week_request
if sh "$CONTROLLER" consume-request; then
    echo "overflowing lease unexpectedly allowed a stop" >&2
    exit 1
fi
grep -q 'invalid:overflow.lease' "$BOLIDE_USER_STATE_DIR/reason"
rm -f "$BOLIDE_USER_LEASE_DIR/overflow.lease"

# A persisted Week boot publishes runtime mode before its early return.
echo week > "$TMP/var/mode"
printf 'durable-alarm-42\n' > "$TMP/var/alarm.generation"
echo inactive > "$TMP/user.state"
rm -f "$BOLIDE_USER_STATE_DIR/alarm.generation"
rm -f "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
sh "$CONTROLLER" initialize
assert_file "$BOLIDE_USER_STATE_DIR/mode" week
assert_file "$BOLIDE_USER_STATE_DIR/applied" off
assert_file "$BOLIDE_USER_STATE_DIR/alarm.generation" durable-alarm-42
grep -q '^phase=boot$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
grep -q '^applied=off$' "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
grep -q '^alarm_generation=durable-alarm-42$' \
    "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
sh "$CONTROLLER" timed-loss-expected

# A stale stopping marker is not accepted as an ordinary boot/committed query.
sed 's/^phase=boot$/phase=stopping/' \
    "$BOLIDE_USER_STATE_DIR/timed-loss.expected" \
    > "$BOLIDE_USER_STATE_DIR/timed-loss.expected.new"
mv "$BOLIDE_USER_STATE_DIR/timed-loss.expected.new" \
    "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
if sh "$CONTROLLER" timed-loss-expected; then
    echo "stale stopping marker accepted as boot/committed evidence" >&2
    exit 1
fi
sh "$CONTROLLER" restore
assert_file "$TMP/var/alarm.generation" durable-alarm-42
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"

# Missing durable generation enters compatibility emergency and creates no
# fabricated runtime Week evidence.
rm -f "$TMP/var/alarm.generation"
echo week > "$TMP/var/mode"
echo inactive > "$TMP/user.state"
rm -f "$BOLIDE_USER_STATE_DIR/alarm.generation" \
    "$BOLIDE_USER_STATE_DIR/timed-loss.expected"
if sh "$CONTROLLER" initialize; then
    echo "missing durable alarm generation unexpectedly accepted Week" >&2
    exit 1
fi
assert_file "$TMP/var/mode" compat-emergency
assert_file "$TMP/user.state" active
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
assert_absent "$BOLIDE_USER_STATE_DIR/alarm.generation"
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"

# Invalid multi-line durable generation has the same fail-safe result.
printf 'durable-one\ndurable-two\n' > "$TMP/var/alarm.generation"
echo week > "$TMP/var/mode"
echo inactive > "$TMP/user.state"
if sh "$CONTROLLER" initialize; then
    echo "invalid durable alarm generation unexpectedly accepted Week" >&2
    exit 1
fi
assert_file "$TMP/var/mode" compat-emergency
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
assert_absent "$BOLIDE_USER_STATE_DIR/timed-loss.expected"

# A crash marker forces compatibility emergency and is cleared only after recovery.
cat > "$BOLIDE_USER_VAR_DIR/stop-in-progress" <<'EOF'
version=1
generation=crash-generation
mode=week
phase=stopping
updated_unix=1700000000
EOF
echo week > "$TMP/var/mode"
echo inactive > "$TMP/user.state"
if ! sh "$CONTROLLER" initialize; then
    echo "interrupted stop recovery did not complete" >&2
    exit 1
fi
assert_file "$TMP/var/mode" compat-emergency
assert_file "$BOLIDE_USER_STATE_DIR/applied" faulted
assert_file "$TMP/user.state" active
assert_absent "$BOLIDE_USER_VAR_DIR/stop-in-progress"

echo "user lifecycle branch tests: ok"
