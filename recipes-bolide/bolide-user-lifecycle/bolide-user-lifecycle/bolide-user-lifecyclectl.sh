#!/bin/sh

set -u

PATH=/usr/bin:/usr/sbin:/bin:/sbin
STATE_DIR=${BOLIDE_USER_STATE_DIR:-/run/bolide/user-lifecycle}
LEASE_DIR=${BOLIDE_USER_LEASE_DIR:-/run/bolide/user-lifecycle/leases}
REQUEST_FILE=${BOLIDE_USER_REQUEST_FILE:-/run/bolide/user-lifecycle/transaction.request}
VAR_DIR=${BOLIDE_USER_VAR_DIR:-/var/lib/bolide/user-lifecycle}
MODE_FILE="$VAR_DIR/mode"
STOP_IN_PROGRESS_FILE="$VAR_DIR/stop-in-progress"
STOP_LOCK_FILE="$STATE_DIR/stop.lock"
STOP_CANCEL_FILE="$STATE_DIR/stop.cancel"
WARM_LOCK_FILE="$STATE_DIR/warmup.lock"
TIMED_EXPECTATION_FILE="$STATE_DIR/timed-loss.expected"
ALARM_GENERATION_FILE="$STATE_DIR/alarm.generation"
DURABLE_ALARM_GENERATION_FILE="$VAR_DIR/alarm.generation"
CONFIG_FILE=${BOLIDE_USER_CONFIG_FILE:-/etc/bolide/user-lifecycle.conf}

SYSTEMCTL_BIN=${BOLIDE_SYSTEMCTL_BIN:-/bin/systemctl}
LOGINCTL_BIN=${BOLIDE_LOGINCTL_BIN:-/bin/loginctl}
DBUS_SEND_BIN=${BOLIDE_DBUS_SEND_BIN:-dbus-send}
DATE_BIN=${BOLIDE_DATE_BIN:-date}
LOGGER_BIN=${BOLIDE_LOGGER_BIN:-logger}
BUSCTL_BIN=${BOLIDE_BUSCTL_BIN:-/usr/bin/busctl}
TIMEOUT_BIN=${BOLIDE_TIMEOUT_BIN:-/usr/bin/timeout}
FLOCK_BIN=${BOLIDE_FLOCK_BIN:-/usr/bin/flock.util-linux}
CONTROLLER_LOCK_FILE="$STATE_DIR/controller.lock"
MODE_MV_BIN=${BOLIDE_USER_MODE_MV_BIN:-mv}

BOLIDE_USER_NAME=ceres
BOLIDE_USER_UID=1000
BOLIDE_USER_RESTORE_SECONDS=60
BOLIDE_USER_RESTORE_RETRIES=1
BOLIDE_USER_REQUEST_MAX_AGE_SECONDS=60
BOLIDE_USER_STOP_GRACE_SECONDS=2
BOLIDE_USER_CANCEL_UI_SECONDS=5
BOLIDE_USER_DISPLAY_OFF_SECONDS=60
BOLIDE_USER_DISPLAY_OFF_RETRY_SECONDS=10
BOLIDE_USER_CONTROLLER_LOCK_WAIT=${BOLIDE_USER_CONTROLLER_LOCK_WAIT:-450}
BOLIDE_USER_SHELL_SERVICE=bolide-shell.service

if [ -r "$CONFIG_FILE" ]; then
    . "$CONFIG_FILE"
fi
BOLIDE_BUSCTL_TIMEOUT_SECONDS=${BOLIDE_BUSCTL_TIMEOUT_SECONDS:-2}

USER_UNIT="user@$BOLIDE_USER_UID.service"
USER_RUNTIME_DIR=${BOLIDE_USER_RUNTIME_DIR:-/run/user/$BOLIDE_USER_UID}
USER_BUS=unix:path=$USER_RUNTIME_DIR/bus

mkdir -p "$STATE_DIR" "$LEASE_DIR" "$VAR_DIR"

log_event()
{
    local level=$1
    local event=$2
    local reason=${3:-}
    "$LOGGER_BIN" -t bolide-user-lifecycle -p "user.$level" \
        "$level event=$event reason=$reason"
}

acquire_controller_lock()
{
    if [ ! -x "$FLOCK_BIN" ]; then
        "$LOGGER_BIN" -t bolide-user-lifecycle \
            err event=controller-lock-unavailable reason=flock-missing
        return 1
    fi
    exec 9> "$CONTROLLER_LOCK_FILE" || return 1
    "$FLOCK_BIN" -x -w "$BOLIDE_USER_CONTROLLER_LOCK_WAIT" 9 || {
        "$LOGGER_BIN" -t bolide-user-lifecycle \
            err event=controller-lock-timeout
        return 1
    }
}

write_state_file()
{
    local name=$1
    local value=$2
    local tmp="$STATE_DIR/.${name}.$$"
    printf '%s\n' "$value" > "$tmp"
    mv "$tmp" "$STATE_DIR/$name"
}

write_state()
{
    local desired=$1
    local applied=$2
    local reason=$3
    write_state_file desired "$desired"
    write_state_file applied "$applied"
    write_state_file reason "$reason"
    write_state_file updated "$("$DATE_BIN" +%s)"
    log_event info state "desired=$desired applied=$applied reason=$reason"
}

read_mode()
{
    if [ -r "$MODE_FILE" ]; then
        cat "$MODE_FILE"
    else
        printf 'compat\n'
    fi
}

write_mode()
{
    local value=$1
    local tmp="$VAR_DIR/.mode.$$"
    printf '%s\n' "$value" > "$tmp" || {
        rm -f "$tmp"
        return 1
    }
    "$MODE_MV_BIN" "$tmp" "$MODE_FILE" || {
        rm -f "$tmp"
        return 1
    }
    write_state_file mode "$value"
}

read_user_state()
{
    local state
    state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$USER_UNIT" 2>/dev/null) ||
        state=unknown
    # A user manager that is rereading its unit files is running.
    [ "$state" != reloading ] || state=active
    printf '%s\n' "$state"
}

wait_unit_terminal()
{
    local unit=$1
    local timeout=$2
    local state
    while [ "$timeout" -gt 0 ]; do
        state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$unit" 2>/dev/null || printf unknown)
        case "$state" in
            inactive|failed) return 0 ;;
            unknown) return 1 ;;
        esac
        sleep 1
        timeout=$((timeout - 1))
    done
    return 1
}

wait_user_active()
{
    local timeout=${1:-30}
    while [ "$timeout" -gt 0 ]; do
        if "$SYSTEMCTL_BIN" is-active --quiet "$USER_UNIT"; then
            return 0
        fi
        sleep 1
        timeout=$((timeout - 1))
    done
    "$SYSTEMCTL_BIN" is-active --quiet "$USER_UNIT"
}

linger_enabled()
{
    [ "$("$LOGINCTL_BIN" show-user "$BOLIDE_USER_NAME" -p Linger --value 2>/dev/null)" = yes ]
}

enable_linger()
{
    durable_resident_mode || return 1
    "$LOGINCTL_BIN" enable-linger "$BOLIDE_USER_NAME" || return 1
    linger_enabled
}

disable_linger()
{
    "$LOGINCTL_BIN" disable-linger "$BOLIDE_USER_NAME" || return 1
    ! linger_enabled
}

durable_awake_mode()
{
    local mode
    [ -r "$MODE_FILE" ] || return 1
    mode=$(cat "$MODE_FILE")
    case "$mode" in
        compat|compat-emergency) return 0 ;;
        *) return 1 ;;
    esac
}

durable_resident_mode()
{
    local mode
    [ -r "$MODE_FILE" ] || return 1
    mode=$(cat "$MODE_FILE")
    case "$mode" in
        compat|compat-emergency|week) return 0 ;;
        *) return 1 ;;
    esac
}

start_user()
{
    durable_awake_mode || {
        log_event err start-user-suppressed durable-mode-not-awake
        return 1
    }
    "$SYSTEMCTL_BIN" start --no-block "$USER_UNIT" || true
    wait_user_active "$BOLIDE_USER_RESTORE_SECONDS"
}

keep_user_warm()
{
    enable_linger || return 1
    "$SYSTEMCTL_BIN" start --no-block "$USER_UNIT" || true
    wait_user_active "$BOLIDE_USER_RESTORE_SECONDS" &&
        wait_user_ui "$BOLIDE_USER_RESTORE_SECONDS"
}

restart_user()
{
    durable_awake_mode || {
        log_event err restart-user-suppressed durable-mode-not-awake
        return 1
    }
    "$SYSTEMCTL_BIN" restart --no-block "$USER_UNIT" || true
    wait_user_active "$BOLIDE_USER_RESTORE_SECONDS"
}

stop_user()
{
    "$SYSTEMCTL_BIN" stop --no-block "$USER_UNIT" || true
    wait_unit_terminal "$USER_UNIT" "$BOLIDE_USER_RESTORE_SECONDS"
}

compositor_ready()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=2000 \
        --dest=org.freedesktop.DBus \
        /org/freedesktop/DBus \
        org.freedesktop.DBus.NameHasOwner \
        string:org.nemomobile.compositor 2>/dev/null |
        grep -q 'boolean true'
}

user_busctl()
{
    [ -x "$TIMEOUT_BIN" ] || return 1
    [ -x "$BUSCTL_BIN" ] || return 1
    case "$BOLIDE_BUSCTL_TIMEOUT_SECONDS" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "$BOLIDE_BUSCTL_TIMEOUT_SECONDS" -gt 0 ] || return 1
    "$TIMEOUT_BIN" --signal=TERM --kill-after=1 \
        "${BOLIDE_BUSCTL_TIMEOUT_SECONDS}s" "$BUSCTL_BIN" "$@"
}

shell_ready()
{
    local shell_unit_path
    local shell_state
    [ -e "$USER_RUNTIME_DIR/bus" ] || return 1
    shell_unit_path=$(
        user_busctl --address="$USER_BUS" --user call \
            org.freedesktop.systemd1 \
            /org/freedesktop/systemd1 \
            org.freedesktop.systemd1.Manager \
            GetUnit s "$BOLIDE_USER_SHELL_SERVICE" 2>/dev/null |
            sed -n 's/^o "\([^"]*\)"$/\1/p'
    ) || return 1
    [ -n "$shell_unit_path" ] || return 1
    shell_state=$(
        user_busctl --address="$USER_BUS" --user get-property \
            org.freedesktop.systemd1 \
            "$shell_unit_path" \
            org.freedesktop.systemd1.Unit \
            ActiveState 2>/dev/null
    ) || return 1
    [ "$shell_state" = 's "active"' ]
}

wait_user_ui()
{
    local timeout=$1
    while [ "$timeout" -gt 0 ]; do
        if compositor_ready && shell_ready; then
            return 0
        fi
        sleep 1
        timeout=$((timeout - 1))
    done
    compositor_ready && shell_ready
}

powerd_display_state()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=3000 \
        --dest=org.bolideos.powerd \
        /org/bolideos/powerd \
        org.bolideos.powerd.ProfileManager.GetDisplayState 2>/dev/null |
        sed 's/\\"/"/g'
}

powerd_display_off()
{
    local reply
    reply=$(powerd_display_state) || return 1
    printf '%s\n' "$reply" |
        grep -q '"state_status":"applied"' &&
        printf '%s\n' "$reply" |
            grep -q '"display_on":false'
}

powerd_display_is_on()
{
    local reply
    reply=$(powerd_display_state) || return 1
    printf '%s\n' "$reply" |
        grep -q '"state_status":"applied"' &&
        printf '%s\n' "$reply" |
            grep -q '"display_on":true'
}

powerd_last_physical_off_ms()
{
    local reply
    reply=$(powerd_display_state) || return 1
    printf '%s\n' "$reply" |
        sed -n 's/.*"last_physical_off_unix_ms":\([0-9][0-9]*\).*/\1/p' |
        head -n 1
}

# A display=on compat request is stale when the user pressed the key to turn
# the panel off after the request was issued: restoring it would light the
# panel again right after the key-off. A missing or unreadable powerd value
# keeps the old behaviour (restore).
compat_display_superseded()
{
    local request=$1
    local issued
    local off_ms
    local off_seconds
    issued=$(request_value "$request" issued_unix 2>/dev/null) || return 1
    case "$issued" in
        ''|*[!0-9]*) return 1 ;;
    esac
    off_ms=$(powerd_last_physical_off_ms) || return 1
    case "$off_ms" in
        ''|*[!0-9]*) return 1 ;;
    esac
    off_seconds=${off_ms%???}
    [ -n "$off_seconds" ] || return 1
    [ "$off_seconds" -ge "$issued" ] || return 1
    log_event info compat-display-superseded \
        "issued_unix=$issued last_physical_off_ms=$off_ms" || true
    return 0
}

powerd_display_on()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=5000 \
        --dest=org.bolideos.powerd \
        /org/bolideos/powerd \
        org.bolideos.powerd.ProfileManager.RequestDisplayState \
        boolean:true >/dev/null 2>&1
}

powerd_display_off_request()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=5000 \
        --dest=org.bolideos.powerd \
        /org/bolideos/powerd \
        org.bolideos.powerd.ProfileManager.RequestDisplayState \
        boolean:false >/dev/null 2>&1
}

wait_powerd_display_off()
{
    local remaining=${1:-5}
    while [ "$remaining" -gt 0 ]; do
        if powerd_display_off; then
            return 0
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    powerd_display_off
}

settle_powerd_display_off()
{
    if powerd_display_off; then
        return 0
    fi
    powerd_display_off_request &&
        wait_powerd_display_off
}

# Cold boot: powerd may still be starting its display backend, so a single
# RequestDisplayState reply can time out while powerd goes on to blank anyway.
# Keep re-requesting within a bounded budget, and return as soon as powerd
# reports the display off (no sleep when it already is).
settle_powerd_display_off_retry()
{
    local budget=${1:-60}
    local interval=${2:-10}
    local since_request
    local started
    local spent

    case "$budget" in ''|*[!0-9]*) budget=60 ;; esac
    case "$interval" in ''|*[!0-9]*|0) interval=10 ;; esac
    since_request=$interval
    while [ "$budget" -gt 0 ]; do
        if powerd_display_off; then
            return 0
        fi
        started=$("$DATE_BIN" +%s)
        if [ "$since_request" -ge "$interval" ]; then
            powerd_display_off_request ||
                log_event warning display-off-request-retry powerd-not-ready
            since_request=0
        else
            sleep 1
        fi
        spent=$(($("$DATE_BIN" +%s) - started))
        [ "$spent" -ge 1 ] || spent=1
        budget=$((budget - spent))
        since_request=$((since_request + spent))
    done
    powerd_display_off
}

wait_powerd_display_on()
{
    local remaining=${1:-$BOLIDE_USER_RESTORE_SECONDS}
    while [ "$remaining" -gt 0 ]; do
        if powerd_display_is_on; then
            return 0
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    powerd_display_is_on
}

restore_display()
{
    powerd_display_on &&
        wait_powerd_display_on "$BOLIDE_USER_RESTORE_SECONDS"
}

# A native boot (power key or RTC alarm) lights the panel without arming
# powerd's inactivity blank, so an unattended boot stayed lit indefinitely.
# Once the UI is restored, an on request arms it. Failure is not fatal.
arm_boot_display_inactivity()
{
    powerd_display_on ||
        log_event warning boot-display-inactivity-arm-failed powerd-request
    return 0
}

request_value()
{
    local file=$1
    local key=$2
    awk -F= -v key="$key" '
        $1 == key {
            count++
            value = substr($0, index($0, "=") + 1)
        }
        END {
            if (count == 1) {
                print value
            } else {
                exit 1
            }
        }
    ' "$file"
}

valid_epoch()
{
    local value=$1
    local length=${#1}
    local first
    local rest

    case "$value" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "$length" -le 10 ] || return 1
    if [ "$length" -lt 10 ]; then
        return 0
    fi
    first=$(printf '%.1s' "$value")
    rest=${value#?}
    case "$first" in
        0|1) return 0 ;;
        2) [ "$rest" -le 147483647 ] ;;
        *) return 1 ;;
    esac
}

read_alarm_generation_file()
{
    local file=$1
    local value
    [ -r "$file" ] || return 1
    [ "$(wc -l < "$file" 2>/dev/null)" -eq 1 ] || return 1
    IFS= read -r value < "$file" || return 1
    [ -n "$value" ] && [ ${#value} -le 128 ] || return 1
    case "$value" in
        *[!A-Za-z0-9._:-]*) return 1 ;;
    esac
    printf '%s\n' "$value"
}

read_alarm_generation()
{
    read_alarm_generation_file "$ALARM_GENERATION_FILE"
}

restore_runtime_alarm_generation()
{
    local value=$1
    local tmp="$ALARM_GENERATION_FILE.$$"
    printf '%s\n' "$value" > "$tmp" || {
        rm -f "$tmp"
        return 1
    }
    mv "$tmp" "$ALARM_GENERATION_FILE"
}

clear_runtime_alarm_generation()
{
    rm -f "$ALARM_GENERATION_FILE"
}

write_stop_marker()
{
    local file=$1
    local generation=$2
    local phase=$3
    local tmp="$file.$$"
    {
        printf 'version=1\n'
        printf 'generation=%s\n' "$generation"
        printf 'mode=week\n'
        printf 'phase=%s\n' "$phase"
        printf 'updated_unix=%s\n' "$("$DATE_BIN" +%s)"
    } > "$tmp"
    mv "$tmp" "$file"
}

acquire_stop_lock()
{
    local generation=$1
    local tmp="$STATE_DIR/.stop-lock.$$"

    [ ! -e "$STOP_LOCK_FILE" ] || return 1
    write_stop_marker "$tmp" "$generation" checking
    if ! ln "$tmp" "$STOP_LOCK_FILE" 2>/dev/null; then
        rm -f "$tmp"
        return 1
    fi
    rm -f "$tmp"
}

stop_lock_generation()
{
    [ -r "$STOP_LOCK_FILE" ] || return 1
    request_value "$STOP_LOCK_FILE" generation
}

release_stop_lock()
{
    local generation=$1
    local locked_generation
    locked_generation=$(stop_lock_generation 2>/dev/null) || return 0
    if [ "$locked_generation" = "$generation" ]; then
        rm -f "$STOP_LOCK_FILE"
    fi
}

cancel_current_stop()
{
    local reason=$1
    local generation
    local tmp="$STOP_CANCEL_FILE.$$"
    generation=$(stop_lock_generation 2>/dev/null) || return 0
    {
        printf 'version=1\n'
        printf 'generation=%s\n' "$generation"
        printf 'reason=%s\n' "$reason"
        printf 'issued_unix=%s\n' "$("$DATE_BIN" +%s)"
    } > "$tmp"
    mv "$tmp" "$STOP_CANCEL_FILE"
}

stop_cancelled()
{
    local generation=$1
    local cancel_generation

    [ -e "$STOP_CANCEL_FILE" ] || return 1
    cancel_generation=$(request_value "$STOP_CANCEL_FILE" generation 2>/dev/null) || {
        STOP_CANCEL_REASON=invalid-marker
        return 0
    }
    if [ "$cancel_generation" != "$generation" ]; then
        rm -f "$STOP_CANCEL_FILE"
        return 1
    fi
    STOP_CANCEL_REASON=$(request_value "$STOP_CANCEL_FILE" reason 2>/dev/null ||
        printf 'cancel-requested')
    return 0
}

clear_stop_artifacts()
{
    local result=0
    rm -f "$STOP_CANCEL_FILE" || result=1
    rm -f "$STOP_IN_PROGRESS_FILE" || result=1
    rm -f "$STOP_LOCK_FILE" || result=1
    rm -f "$WARM_LOCK_FILE" || result=1
    return "$result"
}

write_timed_expectation()
{
    local generation=$1
    local phase=$2
    local applied=$3
    local alarm_generation=$4
    local tmp="$TIMED_EXPECTATION_FILE.$$"
    {
        printf 'version=1\n'
        printf 'generation=%s\n' "$generation"
        printf 'mode=week\n'
        printf 'phase=%s\n' "$phase"
        printf 'applied=%s\n' "$applied"
        printf 'alarm_generation=%s\n' "$alarm_generation"
    } > "$tmp"
    mv "$tmp" "$TIMED_EXPECTATION_FILE"
}

clear_timed_expectation()
{
    rm -f "$TIMED_EXPECTATION_FILE"
}

request_expect()
{
    local file=$1
    local key=$2
    local expected=$3
    local value
    value=$(request_value "$file" "$key") || return 1
    [ "$value" = "$expected" ]
}

validate_request_format()
{
    local file=$1
    local key
    local seen=

    while IFS= read -r line; do
        [ -n "$line" ] || return 1
        [ ${#line} -le 128 ] || return 1
        case "$line" in
            version=*|operation=*|profile=*|issued_unix=*|expires_unix=*|display=*|ui=*|workout=*|sync=*|audio=*|alarm=*|communication=*|settings=*|pairing=*)
                key=${line%%=*}
                case " $seen " in
                    *" $key "*) return 1 ;;
                esac
                seen="$seen $key"
                ;;
            *) return 1 ;;
        esac
    done < "$file"
}

validate_request_times()
{
    local file=$1
    local issued
    local expires
    local now
    issued=$(request_value "$file" issued_unix) || return 1
    expires=$(request_value "$file" expires_unix) || return 1
    valid_epoch "$issued" || return 1
    valid_epoch "$expires" || return 1
    now=$("$DATE_BIN" +%s)
    [ "$issued" -le "$now" ] || return 1
    [ "$expires" -gt "$now" ] || return 1
    [ $((now - issued)) -le "$BOLIDE_USER_REQUEST_MAX_AGE_SECONDS" ]
}

validate_week_request()
{
    local file=$1
    local key
    validate_request_format "$file" || return 1
    validate_request_times "$file" || return 1
    request_expect "$file" version 1 || return 1
    request_expect "$file" operation week-idle || return 1
    request_expect "$file" profile week || return 1
    request_expect "$file" display off || return 1
    for key in ui workout sync audio alarm communication settings pairing; do
        request_expect "$file" "$key" idle || return 1
    done
}

validate_compat_request()
{
    local file=$1
    local display
    validate_request_format "$file" || return 1
    validate_request_times "$file" || return 1
    request_expect "$file" version 1 || return 1
    request_expect "$file" operation compat || return 1
    request_expect "$file" profile compat || return 1
    display=$(request_value "$file" display 2>/dev/null || printf on)
    case "$display" in
        on|preserve) return 0 ;;
        *) return 1 ;;
    esac
}

validate_lease_format()
{
    local file=$1
    local key
    local seen=
    while IFS= read -r line; do
        [ -n "$line" ] || return 1
        [ ${#line} -le 256 ] || return 1
        case "$line" in
            version=*|owner=*|kind=*|active=*|expires_unix=*)
                key=${line%%=*}
                case " $seen " in
                    *" $key "*) return 1 ;;
                esac
                seen="$seen $key"
                ;;
            *) return 1 ;;
        esac
    done < "$file"
}

validate_lease()
{
    local file=$1
    local owner
    local kind
    local active
    local expires
    local now
    validate_lease_format "$file" || return 2
    owner=$(request_value "$file" owner) || return 2
    kind=$(request_value "$file" kind) || return 2
    active=$(request_value "$file" active) || return 2
    expires=$(request_value "$file" expires_unix) || return 2
    [ -n "$owner" ] || return 2
    case "$kind" in
        ui|workout|sync|audio|alarm|communication|settings|pairing) ;;
        *) return 2 ;;
    esac
    case "$active" in
        0|1) ;;
        *) return 2 ;;
    esac
    valid_epoch "$expires" || return 2
    request_expect "$file" version 1 || return 2
    now=$("$DATE_BIN" +%s)
    if [ "$active" -eq 1 ] && [ "$expires" -gt "$now" ]; then
        LEASE_VETO_REASON="$kind:$owner"
        return 1
    fi
    return 0
}

leases_clear()
{
    local lease
    LEASE_VETO_REASON=
    for lease in "$LEASE_DIR"/*.lease; do
        [ -e "$lease" ] || break
        validate_lease "$lease"
        case "$?" in
            0) ;;
            1) return 1 ;;
            *) LEASE_VETO_REASON="invalid:$(basename "$lease")"; return 1 ;;
        esac
    done
}

week_stop_recheck()
{
    local request=$1
    local generation=$2
    local unit_state

    if ! validate_week_request "$request"; then
        WEEK_RECHECK_REASON=request-invalid-during-stop-window
        return 1
    fi
    if stop_cancelled "$generation"; then
        WEEK_RECHECK_REASON="cancel:${STOP_CANCEL_REASON:-requested}"
        return 1
    fi
    if ! powerd_display_off; then
        WEEK_RECHECK_REASON=display-no-longer-off
        return 1
    fi
    if ! leases_clear; then
        WEEK_RECHECK_REASON="lease:${LEASE_VETO_REASON:-active-or-unknown}"
        return 1
    fi
    unit_state=$(read_user_state)
    case "$unit_state" in
        active|activating|deactivating|inactive|failed) ;;
        *)
            WEEK_RECHECK_REASON="user-state:$unit_state"
            return 1
            ;;
    esac
}

rollback_user()
{
    local reason=$1
    log_event warning rollback-user "$reason"
    write_state on transitioning "$reason; recovering compatibility"
    emergency_restore "$reason"
}

# A post-grace failure is usually the user touching the watch while the week
# transaction runs. A healthy compat session must survive that; restarting it
# kills the shell the user is interacting with.
week_cancel_transaction()
{
    local reason=$1

    clear_stop_artifacts
    if [ "$(read_mode)" != week ] &&
        [ "$(read_user_state)" = active ] &&
        wait_user_ui "$BOLIDE_USER_CANCEL_UI_SECONDS"; then
        clear_timed_expectation
        log_event warning week-transaction-cancelled "$reason; user session kept"
        write_state off on "$reason; user session kept"
        return 0
    fi
    rollback_user "$reason; user UI unavailable"
}

enter_week_idle()
{
    local request=$1
    local generation
    local issued
    local expires
    local alarm_generation
    local unit_state

    if ! validate_week_request "$request"; then
        write_state off on "week request rejected: invalid or unknown condition"
        return 1
    fi
    if ! powerd_display_off; then
        write_state off on "week request rejected: display not off"
        return 1
    fi
    if ! leases_clear; then
        write_state off on "week request rejected: ${LEASE_VETO_REASON:-unknown-active-state}"
        return 1
    fi

    issued=$(request_value "$request" issued_unix) || {
        write_state off on "week request rejected: missing generation"
        return 1
    }
    expires=$(request_value "$request" expires_unix) || {
        write_state off on "week request rejected: missing generation"
        return 1
    }
    generation="$issued-$expires-$$"
    if [ -e "$STOP_LOCK_FILE" ] || [ -e "$STOP_IN_PROGRESS_FILE" ]; then
        write_state off on "week request rejected: stop transaction already present"
        return 1
    fi
    if ! acquire_stop_lock "$generation"; then
        write_state off on "week request rejected: stop lock contention"
        return 1
    fi
    if ! write_stop_marker "$STOP_IN_PROGRESS_FILE" "$generation" checking; then
        release_stop_lock "$generation"
        write_state off on "week request rejected: crash marker unavailable"
        return 1
    fi

    if [ "$BOLIDE_USER_STOP_GRACE_SECONDS" -gt 0 ]; then
        sleep "$BOLIDE_USER_STOP_GRACE_SECONDS"
    fi
    if ! week_stop_recheck "$request" "$generation"; then
        local cancel_reason=${WEEK_RECHECK_REASON:-unknown}
        clear_stop_artifacts
        if [ "$(read_user_state)" != active ] || ! shell_ready; then
            rollback_user \
                "week request cancelled: $cancel_reason; user UI unavailable"
        else
            write_state off on "week request cancelled: $cancel_reason"
        fi
        return 1
    fi
    alarm_generation=$(read_alarm_generation) || {
        clear_stop_artifacts
        write_state off on "week request rejected: alarm generation invalid or missing"
        return 1
    }
    if ! write_timed_expectation \
        "$generation" stopping stopping "$alarm_generation"; then
        clear_stop_artifacts
        write_state off on "week request rejected: timed stopping marker unavailable"
        return 1
    fi

    unit_state=$(read_user_state)
    case "$unit_state" in
        active|activating|deactivating|inactive|failed) ;;
        *)
            rollback_user "week request rejected: user state unknown:$unit_state"
            release_stop_lock "$generation"
            return 1
            ;;
    esac

    write_state off transitioning week-idle-lease-accepted
    if ! write_stop_marker "$STOP_IN_PROGRESS_FILE" "$generation" stopping; then
        rollback_user "week transaction failed: stopping marker unavailable"
        release_stop_lock "$generation"
        return 1
    fi
    if ! keep_user_warm; then
        rollback_user "week transaction failed: warm user unavailable"
        release_stop_lock "$generation"
        return 1
    fi
    if ! settle_powerd_display_off; then
        week_cancel_transaction \
            "week transaction failed: display did not reassert off"
        release_stop_lock "$generation"
        return 1
    fi
    if ! week_stop_recheck "$request" "$generation"; then
        week_cancel_transaction \
            "week transaction cancelled after stop: ${WEEK_RECHECK_REASON:-unknown}"
        release_stop_lock "$generation"
        return 1
    fi
    if [ "$(read_user_state)" != active ] || ! shell_ready; then
        week_cancel_transaction "week transaction failed: warm shell unavailable"
        release_stop_lock "$generation"
        return 1
    fi
    if ! week_stop_recheck "$request" "$generation"; then
        week_cancel_transaction \
            "week transaction cancelled at commit: ${WEEK_RECHECK_REASON:-unknown}"
        release_stop_lock "$generation"
        return 1
    fi

    if ! write_mode week; then
        rollback_user "week transaction failed: cannot persist week mode"
        release_stop_lock "$generation"
        return 1
    fi
    if ! write_timed_expectation \
        "$generation" committed off "$alarm_generation"; then
        rollback_user "week transaction failed: cannot commit timed marker"
        release_stop_lock "$generation"
        return 1
    fi
    write_state off off week-idle-applied
    clear_stop_artifacts
}

emergency_restore()
{
    local reason=$1
    local defer_display=${2:-0}
    local retries=0
    if ! write_mode compat-emergency; then
        emergency_wake_transition_failure \
            "$reason; cannot persist compat-emergency"
        return 1
    fi
    if ! clear_timed_expectation ||
        ! clear_stop_artifacts; then
        emergency_wake_transition_failure \
            "$reason; cannot clear Week stop evidence"
        return 1
    fi
    if ! enable_linger; then
        emergency_wake_transition_failure \
            "$reason; linger enable failed, emergency restart suppressed"
        return 1
    fi
    while [ "$retries" -lt "$BOLIDE_USER_RESTORE_RETRIES" ]; do
        if restart_user &&
            wait_user_ui "$BOLIDE_USER_RESTORE_SECONDS" &&
            { [ "$defer_display" -eq 1 ] || restore_display; }; then
            clear_stop_artifacts
            if [ "$defer_display" -eq 1 ]; then
                write_state on faulted \
                    "$reason; user UI restored; display deferred to powerd"
            else
                write_state on faulted \
                    "$reason; compatibility emergency restored"
            fi
            return 0
        fi
        retries=$((retries + 1))
    done
    "$SYSTEMCTL_BIN" start --no-block android-tools-adbd.service || true
    restore_display || true
    write_state on faulted "$reason; retry failed, emergency ADB/display requested"
    return 1
}

emergency_wake_transition_failure()
{
    local reason=$1
    local linger_reason=
    local user_state
    write_state_file mode compat-emergency
    if durable_awake_mode; then
        linger_reason="durable-awake-mode-present"
    else
        if ! disable_linger; then
            stop_user || true
            linger_reason="linger-disable-failed-user-stop-attempted"
        else
            linger_reason="linger-disabled"
        fi
        user_state=$(read_user_state)
        case "$user_state" in
            active|activating)
                if ! stop_user; then
                    linger_reason="$linger_reason;active-user-stop-failed"
                else
                    linger_reason="$linger_reason;active-user-stopped"
                fi
                ;;
        esac
    fi
    "$SYSTEMCTL_BIN" start --no-block android-tools-adbd.service || true
    write_state on faulted \
        "$reason; user start suppressed; $linger_reason; emergency ADB requested"
    return 1
}

restore_user()
{
    local mode
    local recovered_faulted=0
    mode=$(read_mode)
    if [ -e "$STOP_IN_PROGRESS_FILE" ] || [ -e "$STOP_LOCK_FILE" ]; then
        cancel_current_stop "compositor-restore-demand"
        emergency_restore "restore recovered interrupted Week stop"
        return
    fi
    write_state on transitioning restore-requested

    case "$mode" in
        compat)
            enable_linger || {
                emergency_wake_transition_failure \
                    "restore failed: enable linger"
                return 1
            }
            ;;
        compat-emergency)
            recovered_faulted=1
            enable_linger || {
                emergency_wake_transition_failure \
                    "restore failed: enable compat-emergency linger"
                return 1
            }
            ;;
        week)
            if ! write_mode compat; then
                emergency_wake_transition_failure \
                    "restore failed: cannot persist compat wake mode"
                return 1
            fi
            rm -f "$WARM_LOCK_FILE" || {
                emergency_wake_transition_failure \
                    "compat request failed: cannot cancel warm-up"
                return 1
            }
            if ! clear_timed_expectation ||
                ! clear_stop_artifacts; then
                emergency_restore "restore failed: cannot clear Week stop evidence"
                return 1
            fi
            enable_linger || {
                emergency_restore "restore failed: enable linger after week wake"
                return
            }
            ;;
        *)
            if ! write_mode compat-emergency; then
                emergency_wake_transition_failure \
                    "restore failed: unknown mode cannot persist compat-emergency"
                return 1
            fi
            if ! clear_timed_expectation ||
                ! clear_stop_artifacts; then
                emergency_wake_transition_failure \
                    "restore failed: unknown mode evidence cleanup"
                return 1
            fi
            if ! enable_linger; then
                emergency_wake_transition_failure \
                    "restore failed: unknown-mode linger enable"
                return 1
            fi
            write_state on transitioning "unknown mode recovered as compat"
            ;;
    esac

    if start_user &&
        wait_user_ui "$BOLIDE_USER_RESTORE_SECONDS" &&
        restore_display; then
        clear_timed_expectation || {
            emergency_restore "restore cleanup failed: timed marker"
            return 1
        }
        clear_stop_artifacts || {
            emergency_restore "restore cleanup failed: stop artifacts"
            return 1
        }
        if [ "$recovered_faulted" -eq 1 ]; then
            write_state on faulted "compat-emergency user/compositor restored"
        else
            write_state on on "user manager and compositor restored"
        fi
        return 0
    fi

    emergency_restore "initial user/compositor restore failed"
}

warm_week_session()
{
    if [ "$(read_mode)" != week ]; then
        return 0
    fi
    if ! write_warm_lock warming; then
        return 1
    fi
    if ! keep_user_warm; then
        rm -f "$WARM_LOCK_FILE"
        log_event err warm-week user-unavailable
        return 1
    fi
    if [ ! -e "$WARM_LOCK_FILE" ]; then
        return 0
    fi
    if ! settle_powerd_display_off_retry \
        "$BOLIDE_USER_DISPLAY_OFF_SECONDS" \
        "$BOLIDE_USER_DISPLAY_OFF_RETRY_SECONDS"; then
        rm -f "$WARM_LOCK_FILE"
        log_event err warm-week display-off-failed
        return 1
    fi
    rm -f "$WARM_LOCK_FILE" || return 1
    write_state off off "week warm session ready"
}

write_warm_lock()
{
    local phase=$1
    local tmp="$STATE_DIR/.warmup.$$"
    printf 'version=1\nphase=%s\nissued_unix=%s\n' \
        "$phase" "$("$DATE_BIN" +%s)" > "$tmp" || return 1
    mv "$tmp" "$WARM_LOCK_FILE" || {
        rm -f "$tmp"
        return 1
    }
}

initialize_lifecycle()
{
    local mode
    local durable_alarm_generation
    local boot_epoch
    local boot_generation
    mode=$(read_mode)
    if [ -e "$STOP_IN_PROGRESS_FILE" ] || [ -e "$STOP_LOCK_FILE" ]; then
        cancel_current_stop "boot-interrupted-stop"
        emergency_restore "boot recovered interrupted Week stop" 1
        return
    fi
    case "$mode" in
        week)
            durable_alarm_generation=$(read_alarm_generation_file \
                "$DURABLE_ALARM_GENERATION_FILE") || {
                clear_timed_expectation
                clear_runtime_alarm_generation
                emergency_restore \
                    "week boot: durable alarm generation invalid" 1
                return 1
            }
            boot_epoch=$("$DATE_BIN" +%s)
            if ! valid_epoch "$boot_epoch"; then
                clear_timed_expectation
                clear_runtime_alarm_generation
                emergency_restore "week boot: invalid current epoch" 1
                return 1
            fi
            boot_generation="boot-$boot_epoch"
            if ! restore_runtime_alarm_generation "$durable_alarm_generation" ||
                ! write_timed_expectation "$boot_generation" \
                    boot off "$durable_alarm_generation"; then
                clear_timed_expectation
                clear_runtime_alarm_generation
                emergency_restore "week boot: reconstruction write failed" 1
                return 1
            fi
            if ! write_warm_lock boot-warming; then
                clear_timed_expectation
                clear_runtime_alarm_generation
                emergency_restore "week boot: warm lock unavailable" 1
                return 1
            fi
            enable_linger || {
                emergency_restore "week boot: enable linger failed" 1
                return 1
            }
            write_state_file mode week
            write_state off off "week boot: warm user startup pending"
            ;;
        compat)
            write_state_file mode compat
            if ! write_mode compat; then
                emergency_wake_transition_failure \
                    "compat boot failed: cannot persist compat mode"
                return 1
            fi
            enable_linger || {
                emergency_wake_transition_failure \
                    "compat boot: enable linger failed"
                return 1
            }
            if start_user &&
                wait_user_ui "$BOLIDE_USER_RESTORE_SECONDS"; then
                clear_timed_expectation
                clear_stop_artifacts
                write_state on on "compat boot: user manager and shell restored"
                arm_boot_display_inactivity
                return 0
            fi
            emergency_restore "compat boot user/compositor restore failed" 1
            ;;
        compat-emergency)
            write_state_file mode compat-emergency
            durable_awake_mode || {
                emergency_wake_transition_failure \
                    "compat-emergency boot has no durable awake mode"
                return 1
            }
            enable_linger || {
                emergency_wake_transition_failure \
                    "compat-emergency boot: enable linger failed"
                return 1
            }
            if start_user &&
                wait_user_ui "$BOLIDE_USER_RESTORE_SECONDS"; then
                clear_timed_expectation
                clear_stop_artifacts
                write_state on faulted \
                    "compat-emergency boot recovered user and shell"
                arm_boot_display_inactivity
                return 0
            fi
            emergency_restore "compat-emergency boot restore failed" 1
            ;;
        *)
            write_state_file mode "$mode"
            if ! write_mode compat-emergency; then
                emergency_wake_transition_failure \
                    "unknown boot failed: cannot persist compat-emergency"
                return 1
            fi
            if ! enable_linger; then
                emergency_wake_transition_failure \
                    "unknown boot: enable linger failed"
                return 1
            fi
            write_state on transitioning "unknown mode: fail-safe compat"
            emergency_restore "boot encountered unknown mode" 1
            return 1
            ;;
    esac
}

consume_request()
{
    local processing="$STATE_DIR/.transaction-processing.$$"
    local target
    local preserve_display=0
    [ -e "$REQUEST_FILE" ] || {
        write_state unchanged unchanged "no transaction request"
        return 1
    }
    mv "$REQUEST_FILE" "$processing" || return 1

    operation=$(request_value "$processing" operation 2>/dev/null || printf invalid)
    if [ "$operation" = compat ]; then
        if ! validate_compat_request "$processing"; then
            write_state unchanged faulted "compat request rejected: invalid"
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            return 1
        fi
        if request_expect "$processing" display preserve; then
            preserve_display=1
        fi
        if ! write_mode compat; then
            emergency_wake_transition_failure \
                "compat request failed: cannot persist compat mode"
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            return 1
        fi
        if ! clear_timed_expectation ||
            ! clear_stop_artifacts; then
            emergency_wake_transition_failure \
                "compat request failed: cannot clear Week stop evidence"
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            return 1
        fi
        if ! enable_linger; then
            emergency_wake_transition_failure \
                "compat request failed: enable linger"
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            return 1
        fi
        if ! start_user ||
            ! wait_user_ui "$BOLIDE_USER_RESTORE_SECONDS"; then
            emergency_restore "compat request user restore failed" "$preserve_display"
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            return 1
        fi
        if [ "$preserve_display" -eq 1 ]; then
            write_state unchanged unchanged compat-request-applied-display-preserved
        elif compat_display_superseded "$processing"; then
            write_state unchanged unchanged compat-request-applied-display-superseded
        elif restore_display; then
            write_state on on compat-request-applied
        else
            write_state on faulted \
                "compat request display restore failed; user UI retained"
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            return 1
        fi
        target="$STATE_DIR/last-compat.request"
    elif [ "$operation" = week-idle ]; then
        if enter_week_idle "$processing"; then
            target="$STATE_DIR/last-week-idle.request"
        else
            target="$STATE_DIR/last-rejected.request"
            mv "$processing" "$target"
            # Refusing or cancelling while the user session is intact is the
            # normal answer when the watch is in use; the unit counts 75 as
            # success, so only real failures show up as failed.
            [ "$(cat "$STATE_DIR/applied" 2>/dev/null)" != faulted ] || return 1
            case "$(cat "$STATE_DIR/reason" 2>/dev/null)" in
                *" marker unavailable"|*"generation invalid or missing") return 1 ;;
                "week request rejected: "*|"week request cancelled: "*|*"; user session kept") return 75 ;;
            esac
            return 1
        fi
    else
        write_state unchanged unchanged "request rejected: unknown operation"
        mv "$processing" "$STATE_DIR/last-rejected.request"
        return 1
    fi
    mv "$processing" "$target"
}

print_status()
{
    for key in desired applied mode reason updated; do
        if [ -r "$STATE_DIR/$key" ]; then
            printf '%s=%s\n' "$key" "$(cat "$STATE_DIR/$key")"
        else
            printf '%s=unknown\n' "$key"
        fi
    done
    printf 'user_unit=%s\n' "$(read_user_state)"
    printf 'linger=%s\n' "$("$LOGINCTL_BIN" show-user "$BOLIDE_USER_NAME" -p Linger --value 2>/dev/null || printf unknown)"
}

timed_loss_expected()
{
    local requested_generation=${1:-}
    local marker_generation

    [ -r "$STATE_DIR/mode" ] &&
        [ "$(cat "$STATE_DIR/mode")" = week ] &&
        [ -r "$STATE_DIR/applied" ] &&
        [ "$(cat "$STATE_DIR/applied")" = off ] &&
        [ -r "$TIMED_EXPECTATION_FILE" ] &&
        request_expect "$TIMED_EXPECTATION_FILE" version 1 &&
        request_expect "$TIMED_EXPECTATION_FILE" mode week &&
        request_expect "$TIMED_EXPECTATION_FILE" applied off ||
        return 1

    case "$(request_value "$TIMED_EXPECTATION_FILE" phase)" in
        boot|committed) ;;
        *) return 1 ;;
    esac

    if [ -n "$requested_generation" ]; then
        marker_generation=$(request_value \
            "$TIMED_EXPECTATION_FILE" generation) || return 1
        [ "$marker_generation" = "$requested_generation" ] || return 1
    fi
}

case "${1:-}" in
    initialize)
        acquire_controller_lock || exit 1
        initialize_lifecycle
        ;;
    consume-request)
        acquire_controller_lock || exit 1
        consume_request
        ;;
    restore)
        acquire_controller_lock || exit 1
        restore_user
        ;;
    warm-week)
        acquire_controller_lock || exit 1
        warm_week_session
        ;;
    status)
        print_status
        ;;
    timed-loss-expected)
        [ "$#" -le 2 ] || exit 2
        timed_loss_expected "${2:-}"
        ;;
    *)
        printf 'usage: %s {initialize|consume-request|restore|warm-week|status|timed-loss-expected [generation]}\n' "$0" >&2
        exit 2
        ;;
esac
