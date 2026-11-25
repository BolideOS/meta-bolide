#!/bin/sh

set -u

PATH=/usr/bin:/usr/sbin:/bin:/sbin
STATE_DIR=${BOLIDE_SUSPEND_STATE_DIR:-/run/bolide/subsystems}
POLICY_FILE=${BOLIDE_SUSPEND_POLICY_FILE:-/etc/bolide/suspend-policy.conf}
SYSTEMCTL_BIN=${BOLIDE_SYSTEMCTL_BIN:-/bin/systemctl}
DBUS_SEND_BIN=${BOLIDE_DBUS_SEND_BIN:-dbus-send}
LOGGER_BIN=${BOLIDE_LOGGER_BIN:-logger}
AUTOSLEEP_FILE=${BOLIDE_AUTOSLEEP_FILE:-/sys/power/autosleep}
WAKE_LOCK_FILE=${BOLIDE_WAKE_LOCK_FILE:-/sys/power/wake_lock}
BOLIDE_MCE_RESTART_AFTER_COMPOSITOR_READY=1
BOLIDE_COMPOSITOR_WAIT_SECONDS=30
BOLIDE_MCE_LIVENESS_WAIT_SECONDS=15
BOLIDE_MCE_WAKELOCK_SETTLE_SECONDS=10

if [ -r "$POLICY_FILE" ]; then
    . "$POLICY_FILE"
fi

mkdir -p "$STATE_DIR"

log_event()
{
    "$LOGGER_BIN" -t bolide-suspend "$*"
}

write_state()
{
    local state=$1
    local reason=$2
    printf '%s\n' "$state" > "$STATE_DIR/suspend.state"
    printf '%s\n' "$reason" > "$STATE_DIR/suspend.reason"
    log_event "state=$state reason=$reason"
}

mce_ready()
{
    "$SYSTEMCTL_BIN" is-active --quiet mce.service &&
        "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=2000 \
            --dest=com.nokia.mce \
            /com/nokia/mce/request \
            com.nokia.mce.request.get_display_status \
            >/dev/null 2>&1
}

compositor_owned()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=2000 \
        --dest=org.freedesktop.DBus \
        /org/freedesktop/DBus \
        org.freedesktop.DBus.NameHasOwner \
        string:org.nemomobile.compositor 2>/dev/null |
        grep -q 'boolean true'
}

compositor_interface_ready()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=2000 \
        --dest=org.nemomobile.compositor \
        / \
        org.freedesktop.DBus.Introspectable.Introspect 2>/dev/null |
        grep -q 'org.nemomobile.compositor'
}

compositor_ready()
{
    compositor_owned && compositor_interface_ready
}

mce_mux_present()
{
    [ -r "$WAKE_LOCK_FILE" ] && grep -qw mce_mux "$WAKE_LOCK_FILE"
}

wait_for_compositor()
{
    local remaining=$BOLIDE_COMPOSITOR_WAIT_SECONDS
    while [ "$remaining" -gt 0 ]; do
        if compositor_ready; then
            return 0
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    compositor_ready
}

wait_for_mce_liveness()
{
    local remaining=$BOLIDE_MCE_LIVENESS_WAIT_SECONDS
    while [ "$remaining" -gt 0 ]; do
        if mce_ready && compositor_ready; then
            return 0
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    mce_ready && compositor_ready
}

wait_for_mce_mux_release()
{
    local remaining=$BOLIDE_MCE_WAKELOCK_SETTLE_SECONDS
    while [ "$remaining" -gt 0 ] && mce_mux_present; do
        sleep 1
        remaining=$((remaining - 1))
    done
    ! mce_mux_present
}

write_state starting initializing

write_state transitioning waiting-for-compositor
if ! wait_for_compositor; then
    write_state degraded compositor-unavailable-restart-not-attempted
    exit 0
fi

if [ "$BOLIDE_MCE_RESTART_AFTER_COMPOSITOR_READY" -eq 1 ]; then
    write_state transitioning compositor-ready-restarting-mce
    if ! "$SYSTEMCTL_BIN" restart mce.service; then
        write_state faulted mce-restart-failed
        exit 1
    fi
    log_event "mce-restart-requested reason=compositor-ready"
else
    write_state transitioning compositor-ready-restart-disabled
fi

write_state transitioning waiting-for-mce-liveness
if ! wait_for_mce_liveness; then
    write_state faulted mce-liveness-timeout
    exit 1
fi

if [ ! -w "$AUTOSLEEP_FILE" ]; then
    write_state faulted autosleep-control-missing
    exit 1
fi

if ! printf 'mem\n' > "$AUTOSLEEP_FILE"; then
    write_state faulted autosleep-enable-failed
    exit 1
fi
log_event "autosleep=mem"

if [ ! -r "$WAKE_LOCK_FILE" ]; then
    write_state degraded wake-lock-state-unobservable
    exit 0
fi

if mce_mux_present; then
    write_state transitioning mce-live-waiting-for-mce-mux-release
    if ! wait_for_mce_mux_release; then
        write_state degraded mce-mux-retained-external-unlock-disabled
        exit 0
    fi
fi

write_state active autosleep-mce-compositor-ready
