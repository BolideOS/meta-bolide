#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
CONTROLLER="$BASE/bolide-power-config/bolide-subsystemctl.sh"
POWERD_DEPS="$BASE/bolide-power-config/powerd-deps.conf"
ONESHOT="$BASE/bolide-power-config/bolide-android-oneshot.sh"
SUBSYSTEM_UNIT="$BASE/bolide-power-config/bolide-subsystem@.service"
grep -Fxq 'Wants=mce.service' "$POWERD_DEPS"
grep -Fxq 'After=dbus.service mce.service bolide-user-lifecycle-init.service' \
    "$POWERD_DEPS"
if grep -Fq 'com.nokia.mce.request.req_display_state_on' "$CONTROLLER"; then
    echo "touch subsystem is able to write display state" >&2
    exit 1
fi
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-subsystemctl.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

export TEST_ROOT="$TMP"
export BOLIDE_SUBSYSTEM_STATE_DIR="$TMP/state"
export BOLIDE_SUBSYSTEM_CONFIG_FILE="$TMP/subsystems.conf"
export BOLIDE_USER_RUNTIME_DIR="$TMP/run/user/1000"
export BOLIDE_USER_SERVICE_ENV="unix:path=$TMP/run/user/1000/bus"
export BOLIDE_ANDROID_RESULT_DIR="$TMP/android"
export BOLIDE_GETPROP_BIN="$TMP/getprop"
export BOLIDE_SETPROP_BIN="$TMP/setprop"
export BOLIDE_SYSTEMCTL_BIN="$TMP/systemctl"
export BOLIDE_BUSCTL_BIN="$TMP/busctl"
export BOLIDE_LOGGER_BIN=/bin/true
export BOLIDE_SYS_MODULE_ROOT="$TMP/sys/module"
export BOLIDE_MSM_SUBSYS_ROOT="$TMP/sys/bus/msm_subsys/devices"
export BOLIDE_WCNSS_CONTROL="$TMP/dev/wcnss_wlan"
export BOLIDE_WCNSS_PIL_CONTROL="$TMP/sys/kernel/boot_wcnss/boot"
export BOLIDE_WCNSS_PIL_READ_BIN="$TMP/wcnss-pil-read"
export BOLIDE_ADSP_BOOT_CONTROL="$TMP/sys/kernel/boot_adsp/boot"
export BOLIDE_TOUCH_SYSFS_TEST_ROOT="$TMP/sys/bus/i2c/drivers"
export BOLIDE_TOUCH_EASY_WAKE_FILE="$TMP/sys/bus/i2c/drivers/cyttsp5_i2c_adapter/3-0024/easy_wakeup_enable"
export BOLIDE_TOUCH_READ_BIN="$TMP/touch-read"
export BOLIDE_TOUCH_WRITE_BIN="$TMP/touch-write"
export BOLIDE_TOUCH_DISPLAY_SETTLE_SECONDS=0
export BOLIDE_DBUS_SEND_BIN="$TMP/dbus-send"
export BOLIDE_MODPROBE_BIN="$TMP/modprobe"
export BOLIDE_RMMOD_BIN="$TMP/rmmod"
export BOLIDE_PLATFORM_DRIVERS_ROOT="$TMP/sys/bus/platform/drivers"
export BOLIDE_PIL_COLLAPSE_ROOT="$TMP/sys"
export BOLIDE_PIL_SETTLE_WAIT_SECONDS=1
export BOLIDE_SYSTEMD_STOP_WAIT_SECONDS=3
export BOLIDE_ANDROID_ONESHOT_WAIT_SECONDS=1

mkdir -p \
    "$BOLIDE_SUBSYSTEM_STATE_DIR" \
    "$BOLIDE_ANDROID_RESULT_DIR" \
    "$BOLIDE_SYS_MODULE_ROOT" \
    "$BOLIDE_MSM_SUBSYS_ROOT/subsys3" \
    "$BOLIDE_MSM_SUBSYS_ROOT/subsys7" \
    "$BOLIDE_MSM_SUBSYS_ROOT/subsys8" \
    "$BOLIDE_USER_RUNTIME_DIR" \
    "$(dirname "$BOLIDE_WCNSS_CONTROL")" \
    "$(dirname "$BOLIDE_WCNSS_PIL_CONTROL")" \
    "$(dirname "$BOLIDE_ADSP_BOOT_CONTROL")" \
    "$BOLIDE_PLATFORM_DRIVERS_ROOT" \
    "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")" \
    "$TMP/stop-state"
: > "$BOLIDE_SUBSYSTEM_CONFIG_FILE"
: > "$BOLIDE_WCNSS_CONTROL"
printf 'wcnss\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/name"
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
printf '0\n' > "$BOLIDE_WCNSS_PIL_CONTROL"
printf 'adsp\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys7/name"
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys7/state"
printf 'modem\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/name"
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
printf '0\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"
printf '0x01\n' > "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/easy_wakeup_gesture"
printf 'on\n' > "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/sleep_status"
printf 'DRIVER=cyttsp5_i2c_adapter\n' > \
    "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/uevent"
printf 'on\n' > "$TMP/display.state"

cat > "$BOLIDE_GETPROP_BIN" <<'EOF'
#!/bin/sh
name=${1#init.svc.}
if [ "$name" = "${TEST_GETPROP_FAIL_SERVICE:-}" ]; then
    exit 1
fi
if [ "$name" = "${TEST_GETPROP_EMPTY_SERVICE:-}" ]; then
    exit 0
fi
if [ -f "$TEST_ROOT/init.$name.running" ]; then
    echo running
else
    echo stopped
fi
EOF

cat > "$BOLIDE_SETPROP_BIN" <<'EOF'
#!/bin/sh
test "$1" = ctl.start || test "$1" = ctl.stop || exit 1
action=${1#ctl.}
name=$2
if [ "$action" = start ]; then
    case "$name" in
        config_bt_addr|config_bluetooth)
            result=${TEST_BT_CONFIG_RESULT:-success}
            case "$result" in
                missing) ;;
                *) printf '%s\n' "$result" > "$TEST_ROOT/android/$name.result" ;;
            esac
            ;;
        rmt_storage)
            : > "$TEST_ROOT/init.$name.running"
            printf 'ONLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
            ;;
        *)
            : > "$TEST_ROOT/init.$name.running"
            ;;
    esac
else
    rm -f "$TEST_ROOT/init.$name.running"
    if [ "$name" = rmt_storage ] &&
        [ "${TEST_KEEP_MODEM_OFFLINING:-0}" -ne 1 ]; then
        printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
    fi
fi
EOF

cat > "$BOLIDE_SYSTEMCTL_BIN" <<'EOF'
#!/bin/sh
scope=system
if [ "${1:-}" = --user ]; then
    scope=user
    shift
fi
command=$1
shift
if [ "$command" = stop ]; then
    unit=
    for arg do unit=$arg; done
    echo "$scope:stop:$unit" >> "$TEST_ROOT/systemctl.log"
    if [ "$unit" = "${TEST_STOP_HANG_UNIT:-}" ]; then
        rm -f "$TEST_ROOT/stop-state/$scope-${unit}.stopped"
        exit 0
    fi
    case "$unit" in
        bolide-hardware@*.service)
            if [ -n "${TEST_HARDWARE_STOP_STATE:-}" ]; then
                subsystem=${unit#bolide-hardware@}
                subsystem=${subsystem%.service}
                printf '%s\n' "$TEST_HARDWARE_STOP_STATE" > \
                    "$TEST_ROOT/state/hardware-$subsystem.state"
                printf '%s\n' "${TEST_HARDWARE_STOP_REASON:-stopped}" > \
                    "$TEST_ROOT/state/hardware-$subsystem.reason"
            fi
            rm -f "$TEST_ROOT/system-unit.$unit.active"
            ;;
    esac
    : > "$TEST_ROOT/stop-state/$scope-${unit}.stopped"
    exit 0
fi
if [ "$command" = restart ]; then
    unit=$1
    echo "$scope:restart:$unit" >> "$TEST_ROOT/systemctl.log"
    case "$unit" in
        bolide-hardware@bluetooth.service)
            : > "$TEST_ROOT/init.vendor.bluetooth-1-0.running"
            : > "$TEST_ROOT/system-unit.$unit.active"
            ;;
    esac
    exit 0
fi
if [ "$command" = start ]; then
    unit=$1
    echo "$scope:start:$unit" >> "$TEST_ROOT/systemctl.log"
    exit 0
fi
if [ "$command" = is-active ]; then
    unit=
    for arg do unit=$arg; done
    if [ "$unit" = "${TEST_FAILED_UNIT:-}" ]; then
        echo failed
        exit 0
    fi
    case "$unit" in
        bolide-hardware@*.service)
            if [ -f "$TEST_ROOT/system-unit.$unit.active" ]; then
                exit 0
            else
                exit 1
            fi
            ;;
        *)
            exit 0
            ;;
    esac
fi
if [ "$command" = show ]; then
    unit=
    for arg do unit=$arg; done
    if [ "$unit" = user@1000.service ] &&
        [ -n "${TEST_USER_MANAGER_STATE:-}" ]; then
        echo "$TEST_USER_MANAGER_STATE"
        exit 0
    fi
    case "$unit" in
        bolide-hardware@*.service)
            if [ -n "${TEST_HARDWARE_UNIT_STATE:-}" ]; then
                echo "$TEST_HARDWARE_UNIT_STATE"
                exit 0
            fi
            if [ -f "$TEST_ROOT/system-unit.$unit.active" ]; then
                echo active
            else
                echo inactive
            fi
            exit 0
            ;;
    esac
    if [ -f "$TEST_ROOT/stop-state/$scope-${unit}.stopped" ]; then
        echo inactive
    else
        echo active
    fi
    exit 0
fi
if [ "$command" = reset-failed ]; then
    echo "$scope:reset-failed:$1" >> "$TEST_ROOT/systemctl.log"
    exit 0
fi
exit 0
EOF

cat > "$BOLIDE_BUSCTL_BIN" <<'EOF'
#!/bin/sh
if [ -n "${TEST_USER_BUS_FAILURES:-}" ] &&
    [ "${TEST_USER_BUS_FAILURES:-0}" -gt 0 ]; then
    count=0
    if [ -r "$TEST_ROOT/user-bus-failures" ]; then
        count=$(cat "$TEST_ROOT/user-bus-failures")
    fi
    count=$((count + 1))
    printf '%s\n' "$count" > "$TEST_ROOT/user-bus-failures"
    if [ "$count" -le "$TEST_USER_BUS_FAILURES" ]; then
        exit 1
    fi
fi
case "$*" in
    *" LoadUnit s "*)
        unit=
        for argument do unit=$argument; done
        echo "o \"/org/freedesktop/systemd1/unit/$unit\""
        ;;
    *" StartUnit ss "*)
        unit=$9
        "$BOLIDE_SYSTEMCTL_BIN" --user start "$unit"
        echo 'o "/org/freedesktop/systemd1/job/1"'
        ;;
    *" StopUnit ss "*)
        unit=$9
        "$BOLIDE_SYSTEMCTL_BIN" --user stop "$unit"
        echo 'o "/org/freedesktop/systemd1/job/1"'
        ;;
    *" get-property "*" ActiveState")
        unit=${5##*/}
        state=$("$BOLIDE_SYSTEMCTL_BIN" --user show -p ActiveState --value "$unit")
        echo "s \"$state\""
        ;;
    *)
        exit 1
        ;;
esac
EOF

cat > "$BOLIDE_MODPROBE_BIN" <<'EOF'
#!/bin/sh
if [ "${1:-}" = -a ]; then
    shift
fi
for module do
    printf '%s\n' "$module" >> "$TEST_ROOT/modprobe.log"
    mkdir -p "$BOLIDE_SYS_MODULE_ROOT/$module"
    case "$module" in
        wlan)
            printf 'ONLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
            ;;
        audio_adsp_loader)
            printf '1\n' > "$BOLIDE_ADSP_BOOT_CONTROL"
            printf 'ONLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
            ;;
    esac
done
EOF

cat > "$BOLIDE_RMMOD_BIN" <<'EOF'
#!/bin/sh
module=$1
printf '%s\n' "$module" >> "$TEST_ROOT/rmmod.log"
if [ "$module" = audio_q6_notifier ] &&
    [ -d "$BOLIDE_SYS_MODULE_ROOT/audio_apr" ]; then
    exit 1
fi
if [ "$module" = "${TEST_RMMOD_FAIL:-}" ]; then
    exit 1
fi
rmdir "$BOLIDE_SYS_MODULE_ROOT/$module" 2>/dev/null || exit 1
if [ "$module" = audio_adsp_loader ] &&
    [ "${TEST_KEEP_AUDIO_PIL_ONLINE:-0}" -ne 1 ]; then
    printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
fi
EOF

cat > "$BOLIDE_TOUCH_READ_BIN" <<'EOF'
#!/bin/sh
if [ "${TEST_TOUCH_BAD_READBACK:-0}" -eq 1 ] &&
    [ "${1##*/}" = easy_wakeup_enable ]; then
    if [ "${TEST_TOUCH_BAD_VALUE:-0}" -eq 0 ]; then
        echo 0
    else
        echo 1
    fi
    exit 0
fi
exec /bin/cat "$@"
EOF

cat > "$BOLIDE_WCNSS_PIL_READ_BIN" <<'EOF'
#!/bin/sh
if [ "${TEST_WCNSS_PIL_RETAINED:-0}" -eq 1 ]; then
    echo 1
else
    exec /bin/cat "$@"
fi
EOF

cat > "$BOLIDE_TOUCH_WRITE_BIN" <<'EOF'
#!/bin/sh
[ "${TEST_TOUCH_WRITE_FAIL:-0}" -eq 0 ] || exit 1
printf '%s\n' "$2" > "$1"
EOF

cat > "$BOLIDE_DBUS_SEND_BIN" <<'EOF'
#!/bin/sh
case "$*" in
    *com.nokia.mce.request.get_display_status*)
        printf 'string "%s"\n' "$(cat "$TEST_ROOT/display.state")"
        ;;
    *com.nokia.mce.request.req_display_state_on*)
        echo display-wake-request >> "$TEST_ROOT/systemctl.log"
        exit 1
        ;;
    *)
        exit 1
        ;;
esac
EOF

chmod +x \
    "$BOLIDE_GETPROP_BIN" \
    "$BOLIDE_SETPROP_BIN" \
    "$BOLIDE_SYSTEMCTL_BIN" \
    "$BOLIDE_BUSCTL_BIN" \
    "$BOLIDE_MODPROBE_BIN" \
    "$BOLIDE_RMMOD_BIN" \
    "$BOLIDE_TOUCH_WRITE_BIN" \
    "$BOLIDE_TOUCH_READ_BIN" \
    "$BOLIDE_WCNSS_PIL_READ_BIN" \
    "$BOLIDE_DBUS_SEND_BIN"

assert_file()
{
    file=$1
    expected=$2
    [ -r "$file" ] || {
        echo "missing $file" >&2
        exit 1
    }
    [ "$(cat "$file")" = "$expected" ] || {
        echo "unexpected $file: $(cat "$file")" >&2
        exit 1
    }
}

# The Android wrapper writes a real success/failure result marker.
BOLIDE_ANDROID_RESULT_DIR="$BOLIDE_ANDROID_RESULT_DIR" sh "$ONESHOT" wrapper-success /bin/true
assert_file "$BOLIDE_ANDROID_RESULT_DIR/wrapper-success.result" success
if BOLIDE_ANDROID_RESULT_DIR="$BOLIDE_ANDROID_RESULT_DIR" sh "$ONESHOT" wrapper-failure /bin/false; then
    echo "failure marker test unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_ANDROID_RESULT_DIR/wrapper-failure.result" failure:1

# A failed or missing Android oneshot result must fail hardware start.
if TEST_BT_CONFIG_RESULT=failure:23 sh "$CONTROLLER" hardware-start bluetooth; then
    echo "BT setup failure unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" faulted

if TEST_BT_CONFIG_RESULT=missing sh "$CONTROLLER" hardware-start bluetooth; then
    echo "BT setup timeout unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" faulted
unset TEST_BT_CONFIG_RESULT

# Hardware start must consume completed markers and validate the long-running HAL.
sh "$CONTROLLER" hardware-start bluetooth
: > "$TMP/system-unit.bolide-hardware@bluetooth.service.active"
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" active

# A later HAL exit invalidates the RemainAfterExit state.
rm -f "$TEST_ROOT/init.vendor.bluetooth-1-0.running"
if sh "$CONTROLLER" hardware-status bluetooth; then
    echo "stale Bluetooth hardware reported live" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" faulted

# The next bundle start recovers the stale hardware unit before consumers.
sh "$CONTROLLER" start bluetooth
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/bluetooth.state" active
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" active
grep -q 'system:restart:bolide-hardware@bluetooth.service' "$TMP/systemctl.log"

# Stop is issued even if callers may have started from an activating/inactive
# state; terminal inactive state is observed before control returns.
printf 'inactive\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state"
printf 'stopped\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason"
: > "$TMP/system-unit.bolide-hardware@wifi.service.active"
TEST_HARDWARE_STOP_STATE=inactive \
    TEST_HARDWARE_STOP_REASON=stopped \
    TEST_FAILED_UNIT=connman.service \
    sh "$CONTROLLER" stop wifi
grep -q 'system:stop:connman.service' "$TMP/systemctl.log"
grep -q 'system:stop:wpa_supplicant.service' "$TMP/systemctl.log"
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.reason" \
    consumers-stopped-hardware-stopped

# Consumer failure is terminal and blocks hardware teardown.
stop_hardware_count=$(grep -c \
    'system:stop:bolide-hardware@wifi.service' "$TMP/systemctl.log" || true)
if TEST_STOP_HANG_UNIT=connman.service sh "$CONTROLLER" stop wifi; then
    echo "consumer stop timeout unexpectedly reported success" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.reason" consumers-stop-failed
new_stop_hardware_count=$(grep -c \
    'system:stop:bolide-hardware@wifi.service' "$TMP/systemctl.log" || true)
[ "$new_stop_hardware_count" -eq "$stop_hardware_count" ]

printf 'degraded\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state"
printf 'wifi-collapse-evidence-unconfigured\n' > \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason"
: > "$TMP/system-unit.bolide-hardware@audio.service.active"
TEST_HARDWARE_STOP_STATE=degraded \
    TEST_HARDWARE_STOP_REASON=wifi-collapse-evidence-unconfigured \
    sh "$CONTROLLER" stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.reason" \
    'consumers-stopped;hardware-degraded:wifi-collapse-evidence-unconfigured'

# Only a current collapse-evidence degradation may be reported by stop.
TEST_HARDWARE_STOP_STATE=degraded \
    TEST_HARDWARE_STOP_REASON=audio-collapse-evidence-unconfigured \
    sh "$CONTROLLER" stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.reason" \
    'consumers-stopped;hardware-degraded:audio-collapse-evidence-unconfigured'
grep -q 'user:stop:pulseaudio.socket' "$TMP/systemctl.log"

for terminal in \
    wifi:wcnss-state-not-offline \
    wifi:wcnss-pil-release-unconfirmed \
    wifi:wcnss-pil-state-missing \
    wifi:wlan-module-retained \
    wifi:wcnss-pil-reference-retained \
    audio:modem-state-not-offline \
    audio:adsp-pil-release-unconfirmed \
    audio:audio-module-retained
do
    subsystem=${terminal%%:*}
    reason=${terminal#*:}
    : > "$TMP/system-unit.bolide-hardware@$subsystem.service.active"
    if TEST_HARDWARE_STOP_STATE=faulted \
        TEST_HARDWARE_STOP_REASON="$reason" \
        sh "$CONTROLLER" stop "$subsystem"; then
        echo "$subsystem hardware fault unexpectedly reported success: $reason" >&2
        exit 1
    fi
    assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/$subsystem.state" faulted
    assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/$subsystem.reason" \
        "hardware-faulted:$reason"
done

: > "$TMP/system-unit.bolide-hardware@audio.service.active"
if TEST_HARDWARE_STOP_STATE=degraded \
    TEST_HARDWARE_STOP_REASON=adsp-pending \
    sh "$CONTROLLER" stop audio; then
    echo "audio non-collapse degradation unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.reason" \
    hardware-faulted:adsp-pending

# An inactive hardware unit still executes teardown, so fresh collapse evidence
# replaces stale state and can authorize a degraded stop.
printf 'degraded\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state"
printf 'wifi-collapse-evidence-unconfigured\n' > \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason"
sh "$CONTROLLER" stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.reason" \
    'consumers-stopped;hardware-degraded:wifi-collapse-evidence-unconfigured'

# WCNSS stops WLAN consumers first, opens the graceful driver control, and
# remains degraded until both OFFLINE and device-qualified evidence exist.
sh "$CONTROLLER" hardware-start wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" active
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
sh "$CONTROLLER" hardware-stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wifi-collapse-evidence-unconfigured
tail -n 1 "$TMP/rmmod.log" | grep -qx wlan

# Repeated stops survive the graceful control disappearing after release.
rm -f "$BOLIDE_WCNSS_PIL_CONTROL"
sh "$CONTROLLER" hardware-stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" degraded

# A boot that never loaded WLAN cannot turn a retained OFFLINING core into
# degraded success. It is faulted until the matching core observes OFFLINE.
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released"
printf 'OFFLINING\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
if sh "$CONTROLLER" hardware-stop wifi; then
    echo "OFFLINING WCNSS was accepted as degraded success" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wcnss-state-not-offline
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" \
    never-started
if sh "$CONTROLLER" hardware-status wifi; then
    echo "OFFLINING WCNSS status reported healthy" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wcnss-state-not-offline:OFFLINING
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released"
: > "$BOLIDE_WCNSS_PIL_CONTROL"

printf '0\n' > "$TMP/sys/wcnss-rail"
printf '0\n' > "$TMP/sys/wcnss-lock"
sh "$CONTROLLER" hardware-start wifi
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
BOLIDE_WCNSS_PIL_COLLAPSE_FILES="$TMP/sys/wcnss-rail $TMP/sys/wcnss-lock" \
    sh "$CONTROLLER" hardware-stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" inactive
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 0
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wcnss-pil-offline-collapse-verified

sh "$CONTROLLER" hardware-start wifi
printf 'ONLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
if BOLIDE_WCNSS_PIL_COLLAPSE_FILES="$TMP/sys/wcnss-rail" \
    sh "$CONTROLLER" hardware-stop wifi; then
    echo "ONLINE WCNSS was accepted as a degraded stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wcnss-state-not-offline

# A retained WLAN module is a failed hardware stop, never a degraded PIL stop.
sh "$CONTROLLER" hardware-start wifi
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
if TEST_RMMOD_FAIL=wlan sh "$CONTROLLER" hardware-stop wifi; then
    echo "retained WLAN module was accepted as a stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wlan-module-retained

sh "$CONTROLLER" hardware-start wifi
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
if TEST_WCNSS_PIL_RETAINED=1 sh "$CONTROLLER" hardware-stop wifi; then
    echo "retained WCNSS PIL control was accepted as a stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wcnss-pil-reference-retained

# Touch is demand-only and requires exact driver/display/lifecycle readback.
sh "$CONTROLLER" hardware-start touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" active
assert_file "$BOLIDE_TOUCH_EASY_WAKE_FILE" 1
TEST_TOUCH_BAD_READBACK=1 TEST_TOUCH_BAD_VALUE=1 \
    sh "$CONTROLLER" hardware-stop touch >/dev/null 2>&1 && {
        echo "touch stop readback mismatch unexpectedly succeeded" >&2
        exit 1
    }
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-readback-mismatch

TEST_TOUCH_WRITE_FAIL=1 sh "$CONTROLLER" hardware-start touch \
    >/dev/null 2>&1 && {
        echo "retryable touch write failure unexpectedly succeeded" >&2
        exit 1
    }
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-write-retryable-fault
sh "$CONTROLLER" hardware-stop touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" inactive
assert_file "$BOLIDE_TOUCH_EASY_WAKE_FILE" 0

# A never-started inactive touch unit with verified physical easy-wake=0 is
# authoritative no-demand truth, not an unknown stale snapshot.
rm -f \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.reason" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason"
sh "$CONTROLLER" status touch >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.reason" \
    consumers-stopped-hardware-stopped
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" stopped

TEST_HARDWARE_UNIT_STATE=failed sh "$CONTROLLER" hardware-status touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" inactive
grep -q '^system:reset-failed:bolide-hardware@touch.service$' \
    "$TMP/systemctl.log"
printf 'off\n' > "$TMP/display.state"
sh "$CONTROLLER" hardware-stop touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" inactive
printf 'on\n' > "$TMP/display.state"

printf '1\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"
: > "$TMP/system-unit.bolide-hardware@touch.service.active"
sh "$CONTROLLER" start touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" active

printf 'inactive\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state"
printf 'stopped\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason"
TEST_HARDWARE_STOP_STATE=inactive \
    TEST_HARDWARE_STOP_REASON=stopped \
    sh "$CONTROLLER" stop touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.reason" \
    consumers-stopped-hardware-stopped

# The hardware stop cannot execute until the dependent unit's ExecStop exits.
grep -Fxq 'ExecStop=/usr/libexec/bolide-subsystemctl stop-unit %i' \
    "$SUBSYSTEM_UNIT"
grep -Fxq 'StopWhenUnneeded=yes' "$BASE/bolide-power-config/bolide-hardware@.service"
printf '1\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"
: > "$TMP/system-unit.bolide-hardware@touch.service.active"
sh "$CONTROLLER" start touch
cp "$TMP/systemctl.log" "$TMP/before-touch-unit-stop"
sh "$CONTROLLER" stop-unit touch
cmp "$TMP/before-touch-unit-stop" "$TMP/systemctl.log"
sh "$CONTROLLER" status touch >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" stopping
assert_file "$BOLIDE_TOUCH_EASY_WAKE_FILE" 1
sh "$CONTROLLER" hardware-stop touch
rm "$TMP/system-unit.bolide-hardware@touch.service.active"
sh "$CONTROLLER" status touch >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/touch.reason" consumers-stopped-hardware-stopped
assert_file "$BOLIDE_TOUCH_EASY_WAKE_FILE" 0

sh "$CONTROLLER" hardware-start sensors
: > "$TMP/system-unit.bolide-hardware@sensors.service.active"
sh "$CONTROLLER" start sensors
sh "$CONTROLLER" stop-unit sensors
if grep -Fxq 'system:stop:bolide-hardware@sensors.service' "$TMP/systemctl.log"; then
    echo "sensor ExecStop issued a competing hardware stop job" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.state" stopping
sh "$CONTROLLER" status sensors >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.state" stopping
sh "$CONTROLLER" hardware-stop sensors
sh "$CONTROLLER" status sensors >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.state" stopping
rm "$TMP/system-unit.bolide-hardware@sensors.service.active"
: > "$TMP/stop-state/system-bolide-subsystem@sensors.service.stopped"
sh "$CONTROLLER" status sensors >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.reason" consumers-stopped-hardware-stopped

# A missing property after a managed stop is not terminal proof.
printf 'stopping\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.state"
printf 'consumers-stopped;hardware-stop-pending\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.reason"
TEST_GETPROP_EMPTY_SERVICE=vendor.sensors-hal-1-0 sh "$CONTROLLER" status sensors >/dev/null
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/sensors.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-sensors.reason" sensor-stack-stop-unverified

# Failed Android readback must not leave a success-shaped stop marker.
if TEST_GETPROP_FAIL_SERVICE=vendor.sensors-hal-1-0 \
    sh "$CONTROLLER" hardware-stop sensors; then
    echo "unreadable sensor HAL state accepted as stopped" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-sensors.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-sensors.reason" sensor-stack-stop-unverified

# Beluga has no LTE consumer. The removable Android holder is demand-owned;
# OFFLINING is a fault until the core reaches OFFLINE.
sh "$CONTROLLER" hardware-start modem
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" active
sh "$CONTROLLER" hardware-stop modem
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.reason" \
    modem-collapse-evidence-unconfigured
assert_file "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state" OFFLINE

sh "$CONTROLLER" hardware-start modem
printf 'OFFLINING\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
if TEST_KEEP_MODEM_OFFLINING=1 sh "$CONTROLLER" stop modem; then
    echo "OFFLINING modem was accepted as degraded success" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/modem.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/modem.reason" hardware-stop-failed
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.reason" \
    modem-state-not-offline

if TEST_KEEP_MODEM_OFFLINING=1 sh "$CONTROLLER" hardware-status modem; then
    echo "OFFLINING modem status reported healthy" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.reason" \
    modem-state-not-offline:OFFLINING
rm -f \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.reason"
if TEST_KEEP_MODEM_OFFLINING=1 sh "$CONTROLLER" hardware-status modem; then
    echo "OFFLINING modem without an active holder reported healthy" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" faulted
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"

# Readback, missing, outside-allowlist and gesture failures are faults.
TEST_TOUCH_BAD_READBACK=1 TEST_TOUCH_BAD_VALUE=0 \
    sh "$CONTROLLER" hardware-start touch >/dev/null 2>&1 && {
        echo "touch readback mismatch unexpectedly succeeded" >&2
        exit 1
    }
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-readback-mismatch

rm -f "$BOLIDE_TOUCH_EASY_WAKE_FILE"
sh "$CONTROLLER" hardware-start touch >/dev/null 2>&1 && {
    echo "missing touch node unexpectedly succeeded" >&2
    exit 1
}
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-node-missing
printf '0\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"

mkdir -p "$TMP/outside/3-0024"
printf '0\n' > "$TMP/outside/3-0024/easy_wakeup_enable"
if BOLIDE_TOUCH_EASY_WAKE_FILE="$TMP/outside/3-0024/easy_wakeup_enable" \
    sh "$CONTROLLER" hardware-start touch >/dev/null 2>&1; then
    echo "outside touch path unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-node-outside-allowlist

for invalid_gesture in '0x00' '0x02' '1?'; do
    printf '%s\n' "$invalid_gesture" > \
        "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/easy_wakeup_gesture"
    sh "$CONTROLLER" hardware-start touch >/dev/null 2>&1 && {
        echo "invalid easy-wake gesture unexpectedly succeeded" >&2
        exit 1
    }
    assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
        touch-easy-wake-gesture-not-one
done
printf '1\n' > "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/easy_wakeup_gesture"
sh "$CONTROLLER" hardware-start touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" active
printf '0x01\n' > "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/easy_wakeup_gesture"

printf 'DRIVER=other-touch\n' > \
    "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/uevent"
sh "$CONTROLLER" hardware-start touch >/dev/null 2>&1 && {
    echo "mismatched touch driver uevent unexpectedly succeeded" >&2
    exit 1
}
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-driver-uevent-mismatch
printf 'DRIVER=cyttsp5_i2c_adapter\n' > \
    "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/uevent"

mkdir -p "$BOLIDE_TOUCH_SYSFS_TEST_ROOT/cyttsp5_i2c_adapter/3-0025"
printf '0\n' > \
    "$BOLIDE_TOUCH_SYSFS_TEST_ROOT/cyttsp5_i2c_adapter/3-0025/easy_wakeup_enable"
printf 'DRIVER=cyttsp5_i2c_adapter\n' > \
    "$BOLIDE_TOUCH_SYSFS_TEST_ROOT/cyttsp5_i2c_adapter/3-0025/uevent"
sh "$CONTROLLER" hardware-start touch >/dev/null 2>&1 && {
    echo "ambiguous touch devices unexpectedly succeeded" >&2
    exit 1
}
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-node-ambiguous
rm -f \
    "$BOLIDE_TOUCH_SYSFS_TEST_ROOT/cyttsp5_i2c_adapter/3-0025/easy_wakeup_enable" \
    "$BOLIDE_TOUCH_SYSFS_TEST_ROOT/cyttsp5_i2c_adapter/3-0025/uevent"
rmdir "$BOLIDE_TOUCH_SYSFS_TEST_ROOT/cyttsp5_i2c_adapter/3-0025"

rm -f "$TMP/systemctl.log"
printf 'off\n' > "$TMP/display.state"
printf 'off\n' > "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/sleep_status"
sh "$CONTROLLER" hardware-start touch \
    >/dev/null 2>&1 && {
        echo "touch write with MCE display OFF succeeded" >&2
        exit 1
    }
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-display-must-be-on
assert_file "$TMP/display.state" off
assert_file "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/sleep_status" off
if grep -q '^display-wake-request$' "$TMP/systemctl.log" 2>/dev/null; then
    echo "touch controller requested display wake" >&2
    exit 1
fi
printf 'on\n' > "$TMP/display.state"
printf 'on\n' > "$(dirname "$BOLIDE_TOUCH_EASY_WAKE_FILE")/sleep_status"
sh "$CONTROLLER" hardware-start touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" active

# Beluga retains APR driver registrations after audio_apr is unloaded. A second
# insertion can kernel-oops on duplicate driver registration, so start must fail
# before invoking modprobe when that residue is present.
: > "$TMP/modprobe.log"
mkdir -p "$BOLIDE_PLATFORM_DRIVERS_ROOT/apr_audio_svc"
if sh "$CONTROLLER" hardware-start audio; then
    echo "audio restart with stale APR driver registration succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
if grep -q '^audio_' "$TMP/modprobe.log"; then
    echo "audio restart invoked modprobe despite stale APR registration" >&2
    exit 1
fi
rmdir "$BOLIDE_PLATFORM_DRIVERS_ROOT/apr_audio_svc"

# Audio unloads its modules in the reverse list, releases the ADSP PIL through
# the driver's boot=0 control, and requires exact OFFLINE/collapse evidence.
sh "$CONTROLLER" hardware-start audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" active
printf '0\n' > "$TMP/sys/adsp-rail"
printf '0\n' > "$TMP/sys/adsp-lock"
BOLIDE_ADSP_PIL_COLLAPSE_FILES="$TMP/sys/adsp-rail $TMP/sys/adsp-lock" \
    sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" inactive
assert_file "$BOLIDE_ADSP_BOOT_CONTROL" 0
grep -A1 '^audio_q6$' "$TMP/rmmod.log" | grep -q '^audio_adsp_loader$'
grep -A1 '^audio_apr$' "$TMP/rmmod.log" |
    grep -q '^audio_q6_notifier$'

sh "$CONTROLLER" hardware-start audio
if TEST_KEEP_AUDIO_PIL_ONLINE=1 sh "$CONTROLLER" hardware-stop audio; then
    echo "ONLINE ADSP was accepted as a degraded stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    modem-state-not-offline

sh "$CONTROLLER" hardware-start audio
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys7/state"
if TEST_RMMOD_FAIL=audio_q6 sh "$CONTROLLER" hardware-stop audio; then
    echo "retained audio module was accepted as a stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    audio-module-retained

sh "$CONTROLLER" hardware-start audio
sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    audio-collapse-evidence-unconfigured
TEST_HARDWARE_UNIT_STATE=failed sh "$CONTROLLER" hardware-status audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    audio-collapse-evidence-unconfigured
grep -q '^system:reset-failed:bolide-hardware@audio.service$' \
    "$TMP/systemctl.log"

# A second stop reissues the write-only ADSP release control after the loader
# and every audio module are already absent.
sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    audio-collapse-evidence-unconfigured
assert_file "$BOLIDE_ADSP_BOOT_CONTROL" 0

# The loader control disappears on Beluga after release. A boot-scoped receipt
# keeps the completed transaction idempotent, and a new start invalidates it.
rm -f "$BOLIDE_ADSP_BOOT_CONTROL"
sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    audio-collapse-evidence-unconfigured

# A boot that never created the loader control, module or ADSP subsystem is a
# distinct terminal never-started result, not post-OFFLINE collapse evidence.
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.pil-released"
sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    adsp-pil-never-started
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.pil-released" \
    never-started
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"

: > "$BOLIDE_ADSP_BOOT_CONTROL"
sh "$CONTROLLER" hardware-start audio
test ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.pil-released"

# A briefly unavailable user bus is retried, then consumers are stopped before
# boot-owned audio hardware is released.
sh "$CONTROLLER" hardware-start audio
TEST_USER_BUS_FAILURES=2 sh "$CONTROLLER" stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded
test ! -d "$BOLIDE_SYS_MODULE_ROOT/audio_q6_notifier"

# A terminal user manager proves there cannot be active user consumers.
sh "$CONTROLLER" hardware-start audio
TEST_USER_MANAGER_STATE=inactive \
    BOLIDE_USER_RUNTIME_DIR="$TMP/no-user-runtime" \
    sh "$CONTROLLER" stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded

# Status detects boot-owned audio residue without a recorded active unit.
sh "$CONTROLLER" hardware-start audio
rm -f \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/name"
if sh "$CONTROLLER" hardware-status audio; then
    echo "boot-owned audio modules reported healthy without an active unit" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
grep -Fxq 'modules-without-active-unit:inactive' \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason"

sh "$CONTROLLER" status

# A RemainAfterExit unit cannot overwrite failed liveness.
printf '1\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi-control"
rm -rf "$BOLIDE_SYS_MODULE_ROOT/wlan"
: > "$TMP/system-unit.bolide-hardware@wifi.service.active"
printf 'active\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state"
if sh "$CONTROLLER" hardware-status wifi; then
    echo "active stale hardware unit reported live" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" faulted

# Activating units remain transitional; failed live units are explicit faults.
TEST_HARDWARE_UNIT_STATE=activating sh "$CONTROLLER" hardware-status touch \
    >/dev/null 2>&1 || true
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" transitioning
printf '1\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"
if TEST_HARDWARE_UNIT_STATE=failed sh "$CONTROLLER" hardware-status touch; then
    echo "failed service with live touch hardware reported healthy" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" faulted

echo "subsystemctl branch tests: ok"
