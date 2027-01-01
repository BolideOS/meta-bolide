#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
CONTROLLER="$BASE/bolide-power-config/bolide-subsystemctl.sh"
POWERD_DEPS="$BASE/bolide-power-config/powerd-deps.conf"
ONESHOT="$BASE/bolide-power-config/bolide-android-oneshot.sh"
SUBSYSTEM_UNIT="$BASE/bolide-power-config/bolide-subsystem@.service"
grep -Fxq 'After=dbus.service' \
    "$POWERD_DEPS"
grep -Fxq 'Environment=BOLIDE_NATIVE_DISPLAY=1' "$POWERD_DEPS"
if grep -Fq 'com.nokia.mce' "$CONTROLLER"; then
    echo "touch subsystem still uses MCE" >&2
    exit 1
fi
NGFD_UNIT="$BASE/bolide-power-config/bolide-ngfd.service"
NGFD_ACTIVATION="$BASE/bolide-power-config/com.nokia.NonGraphicFeedback1.Backend.system-service"
# ngfd drives the vibrator; it is activated on the system bus where it owns its
# name and must not depend on PulseAudio or the audio hardware bundle.
grep -Fxq 'BusName=com.nokia.NonGraphicFeedback1.Backend' "$NGFD_UNIT"
# libngf never D-Bus-activates ngfd: without the session link, no vibration.
grep -q 'user@1000.service.wants/bolide-ngfd.service' \
    "$BASE/bolide-power-config_1.0.bb"
grep -Fxq 'User=ceres' "$NGFD_UNIT"
# Stopping user@1000 (data export quiesce) must stop ngfd, not restart the manager.
grep -Fxq 'BindsTo=user@1000.service' "$NGFD_UNIT"
if grep -Fxq 'Wants=user@1000.service' "$NGFD_UNIT"; then
    echo "ngfd unit would pull user@1000 back up after a stop" >&2
    exit 1
fi
if grep -Eq 'pulseaudio|bolide-subsystemctl|ExecCondition|Requires=' "$NGFD_UNIT"; then
    echo "ngfd unit depends on the audio bundle" >&2
    exit 1
fi
grep -Fxq 'Name=com.nokia.NonGraphicFeedback1.Backend' "$NGFD_ACTIVATION"
grep -Fxq 'SystemdService=bolide-ngfd.service' "$NGFD_ACTIVATION"
grep -Fxq 'User=ceres' "$NGFD_ACTIVATION"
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
export BOLIDE_BT_ADDRESS_BIN="$TMP/bt-address"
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
export BOLIDE_WCNSS_BT_SETTLE_SECONDS=0
export BOLIDE_SYSTEMD_STOP_WAIT_SECONDS=3
export BOLIDE_SYSTEMD_START_WAIT_SECONDS=5
export BOLIDE_ANDROID_ONESHOT_WAIT_SECONDS=1
export BOLIDE_SENSOR_DATA_DEVICE="$TMP/dev/snshub_data"
export BOLIDE_SENSOR_BATCH_DEVICE="$TMP/dev/sns_batch"
export BOLIDE_SENSOR_CONTROL_DEVICE="$TMP/dev/std_sns"
export BOLIDE_GNSS_DEVICE="$TMP/dev/gps_data"
export BOLIDE_GNSS_CLIENT="$TMP/bolide-gnss"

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
: > "$BOLIDE_SENSOR_DATA_DEVICE"
: > "$BOLIDE_SENSOR_BATCH_DEVICE"
: > "$BOLIDE_SENSOR_CONTROL_DEVICE"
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

cat > "$BOLIDE_BT_ADDRESS_BIN" <<'EOF'
#!/bin/sh
[ -x "$BOLIDE_GETPROP_BIN" ] && [ -x "$BOLIDE_SETPROP_BIN" ] || exit 1
if [ ! -e "$TEST_ROOT/init.vendor.bluetooth-1-0.running" ]; then
    echo before-hal > "$TEST_ROOT/bt-address.log"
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
            if [ -n "${TEST_HARDWARE_UNIT_DEACTIVATING:-}" ] &&
                [ ! -f "$TEST_ROOT/stop-state/$scope-${unit}.stopped" ]; then
                echo deactivating
                exit 0
            fi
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
    if [ "$scope" = user ] && [ "$unit" = "${TEST_ACTIVATING_UNIT:-}" ]; then
        polls=0
        [ -r "$TEST_ROOT/activating-polls" ] &&
            polls=$(cat "$TEST_ROOT/activating-polls")
        if [ "$polls" -lt "${TEST_ACTIVATING_POLLS:-0}" ]; then
            printf '%s\n' "$((polls + 1))" > "$TEST_ROOT/activating-polls"
            echo activating
            exit 0
        fi
    fi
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
    *" ResetFailedUnit s "*)
        unit=$9
        printf '%s\n' "$unit" >> "$TEST_ROOT/reset-failed.log"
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
if [ "$module" = "${TEST_RMMOD_FAIL:-}" ]; then
    exit 1
fi
rmdir "$BOLIDE_SYS_MODULE_ROOT/$module" 2>/dev/null || exit 1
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
if [ "${TEST_TOUCH_WRITE_FAILURES:-0}" -gt 0 ]; then
    attempts=0
    [ -r "$TEST_ROOT/touch-write-attempts" ] &&
        attempts=$(cat "$TEST_ROOT/touch-write-attempts")
    attempts=$((attempts + 1))
    printf '%s\n' "$attempts" > "$TEST_ROOT/touch-write-attempts"
    [ "$attempts" -gt "$TEST_TOUCH_WRITE_FAILURES" ] || exit 1
fi
printf '%s\n' "$2" > "$1"
EOF

cat > "$BOLIDE_DBUS_SEND_BIN" <<'EOF'
#!/bin/sh
case "$*" in
    *org.bolideos.powerd.ProfileManager.GetDisplayState*)
        if [ "$(cat "$TEST_ROOT/display.state")" = on ]; then
            printf 'string "{"state_status":"applied","display_on":true}"\n'
        else
            printf 'string "{"state_status":"applied","display_on":false}"\n'
        fi
        ;;
    *)
        exit 1
        ;;
esac
EOF

chmod +x \
    "$BOLIDE_GETPROP_BIN" \
    "$BOLIDE_SETPROP_BIN" \
    "$BOLIDE_BT_ADDRESS_BIN" \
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

# Bluetooth holds the shared wcnss PIL reference before the HAL starts. The
# kernel brings the core ONLINE when the control is written, so the test
# pre-seeds that state.
printf '0\n' > "$BOLIDE_WCNSS_PIL_CONTROL"
printf 'ONLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"

# A failed or missing Android oneshot result must fail hardware start and give
# the wcnss reference back.
if TEST_BT_CONFIG_RESULT=failure:23 sh "$CONTROLLER" hardware-start bluetooth; then
    echo "BT setup failure unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" faulted
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 0
[ -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" ]

if TEST_BT_CONFIG_RESULT=missing sh "$CONTROLLER" hardware-start bluetooth; then
    echo "BT setup timeout unexpectedly succeeded" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" faulted
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 0
unset TEST_BT_CONFIG_RESULT

# Hardware start must consume completed markers and validate the long-running HAL.
# The address is settled while the HAL is still down.
sh "$CONTROLLER" hardware-start bluetooth
assert_file "$TMP/bt-address.log" before-hal
: > "$TMP/system-unit.bolide-hardware@bluetooth.service.active"
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" active
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
[ -r "$BOLIDE_SUBSYSTEM_STATE_DIR/wcnss-hold.uptime" ]
[ ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" ]
rm -f "$TMP/system-unit.bolide-hardware@bluetooth.service.active"

# Pronto opens its Bluetooth channels only after the NV download, so a fresh
# hold delays the HAL until the settle time has passed.
rm -f "$TEST_ROOT/init.vendor.bluetooth-1-0.running"
printf '0\n' > "$BOLIDE_WCNSS_PIL_CONTROL"
wait_start=$(date +%s)
BOLIDE_WCNSS_BT_SETTLE_SECONDS=2 sh "$CONTROLLER" hardware-start bluetooth
[ "$(($(date +%s) - wait_start))" -ge 1 ]
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
: > "$TMP/system-unit.bolide-hardware@bluetooth.service.active"

# The kernel publishes the PIL control only after /dev/wcnss_wlan is first
# opened, so a Bluetooth start before any Wi-Fi start must open it itself.
saved_pil=$(cat "$BOLIDE_WCNSS_PIL_CONTROL")
rm -f "$TEST_ROOT/init.vendor.bluetooth-1-0.running" \
    "$BOLIDE_WCNSS_PIL_CONTROL" "$BOLIDE_WCNSS_CONTROL" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/wcnss-hold.uptime"
if sh "$CONTROLLER" hardware-start bluetooth; then
    echo "BT start without the wcnss device unexpectedly succeeded" >&2
    exit 1
fi
grep -q wcnss-wlan-control-missing \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.reason"
mkfifo "$BOLIDE_WCNSS_CONTROL"
rm -f "$TMP/wcnss-opened"
(: > "$BOLIDE_WCNSS_CONTROL" && : > "$TMP/wcnss-opened") &
opener=$!
if sh "$CONTROLLER" hardware-start bluetooth; then
    echo "BT start without the PIL control unexpectedly succeeded" >&2
    exit 1
fi
wait_opened=0
for _ in 1 2 3; do
    if [ -e "$TMP/wcnss-opened" ]; then
        wait_opened=1
        break
    fi
    sleep 1
done
kill "$opener" 2>/dev/null || true
[ "$wait_opened" = 1 ]
grep -q wcnss-pil-control-missing \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.reason"
rm -f "$BOLIDE_WCNSS_CONTROL"
: > "$BOLIDE_WCNSS_CONTROL"
printf '%s\n' "$saved_pil" > "$BOLIDE_WCNSS_PIL_CONTROL"

# A hold that predates this start does not delay it again.
printf '0\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/wcnss-hold.uptime"
wait_start=$(date +%s)
BOLIDE_WCNSS_BT_SETTLE_SECONDS=30 sh "$CONTROLLER" hardware-start bluetooth
[ "$(($(date +%s) - wait_start))" -lt 10 ]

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

# Bluetooth stop gives the wcnss reference back unless WLAN still needs it.
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released"
mkdir -p "$BOLIDE_SYS_MODULE_ROOT/wlan"
sh "$CONTROLLER" hardware-stop bluetooth
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.reason" \
    bluetooth-wcnss-held-by-wifi
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
[ ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" ]

# Stopping WLAN while the Bluetooth HAL runs also leaves the reference alone.
: > "$TEST_ROOT/init.vendor.bluetooth-1-0.running"
sh "$CONTROLLER" hardware-stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wifi-wcnss-held-by-bluetooth
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
[ ! -d "$BOLIDE_SYS_MODULE_ROOT/wlan" ]

# The last consumer out releases the core and reports the designed degraded
# terminal state while collapse evidence stays unconfigured.
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
sh "$CONTROLLER" hardware-stop bluetooth
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.reason" \
    bluetooth-collapse-evidence-unconfigured
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 0
[ -r "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" ]
[ ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/wcnss-hold.uptime" ]
rm -f "$TEST_ROOT/init.vendor.bluetooth-1-0.running"
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released"

# With WCNSS_PARK the last consumer out keeps the booted core and the PIL
# reference, so no stale RPM votes are left behind, and reports a healthy
# inactive state.
export BOLIDE_WCNSS_PARK=1
printf 'ONLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
printf '1\n' > "$BOLIDE_WCNSS_PIL_CONTROL"
sh "$CONTROLLER" hardware-stop bluetooth
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.reason" \
    wcnss-parked-online
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
[ -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.parked" ]
[ ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" ]
sh "$CONTROLLER" hardware-stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.reason" \
    wcnss-parked-online
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
# Starting again takes the parked core over and clears the marker.
sh "$CONTROLLER" hardware-start bluetooth
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-bluetooth.state" active
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 1
[ ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.parked" ]
# A core that is not ONLINE has nothing to park and takes the release path.
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys3/state"
sh "$CONTROLLER" hardware-stop bluetooth
assert_file "$BOLIDE_WCNSS_PIL_CONTROL" 0
[ ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.parked" ]
[ -r "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released" ]
unset BOLIDE_WCNSS_PARK
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-wifi.pil-released"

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
    audio:audio-rmt-storage-retained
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

# systemd already stopping the StopWhenUnneeded hardware unit is waited for.
# A second concurrent teardown raced it on the watch and rmmod found the WLAN
# module already unloading.
rm -f "$TMP/stop-state/system-bolide-hardware@wifi.service.stopped" \
    "$TMP/system-unit.bolide-hardware@wifi.service.active"
stop_hardware_count=$(grep -c \
    'system:stop:bolide-hardware@wifi.service' "$TMP/systemctl.log" || true)
rmmod_count=$(wc -l < "$TMP/rmmod.log")
TEST_HARDWARE_UNIT_DEACTIVATING=1 \
    TEST_HARDWARE_STOP_STATE=degraded \
    TEST_HARDWARE_STOP_REASON=wifi-collapse-evidence-unconfigured \
    sh "$CONTROLLER" stop wifi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/wifi.reason" \
    'consumers-stopped;hardware-degraded:wifi-collapse-evidence-unconfigured'
new_stop_hardware_count=$(grep -c \
    'system:stop:bolide-hardware@wifi.service' "$TMP/systemctl.log" || true)
[ "$new_stop_hardware_count" -eq "$((stop_hardware_count + 1))" ]
[ "$(wc -l < "$TMP/rmmod.log")" -eq "$rmmod_count" ]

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
sh "$CONTROLLER" start touch
TEST_HARDWARE_UNIT_STATE=inactive \
    sh "$CONTROLLER" hardware-status touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" active
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    easy-wake-enabled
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

sh "$CONTROLLER" hardware-start touch
rm -f "$TMP/touch-write-attempts"
TEST_TOUCH_WRITE_FAILURES=6 \
    sh "$CONTROLLER" hardware-stop touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" inactive
assert_file "$BOLIDE_TOUCH_EASY_WAKE_FILE" 0
printf 'faulted\n' > \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state"
printf 'touch-write-retryable-fault\n' > \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason"
printf '1\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"
TEST_HARDWARE_UNIT_STATE=failed \
    sh "$CONTROLLER" hardware-status touch >/dev/null 2>&1 && {
        echo "failed touch unit hid a retryable stop fault" >&2
        exit 1
    }
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.reason" \
    touch-write-retryable-fault
sh "$CONTROLLER" hardware-stop touch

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
printf '1\n' > "$BOLIDE_TOUCH_EASY_WAKE_FILE"
sh "$CONTROLLER" hardware-stop touch
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-touch.state" inactive
assert_file "$BOLIDE_TOUCH_EASY_WAKE_FILE" 0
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
: > "$TMP/stop-state/system-bolide-subsystem@touch.service.stopped"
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

# Audio releases the ADSP PIL through the driver's boot=0 control, leaves its
# modules resident (rmmod hangs in audio_stub's driver_detach on Beluga), and
# requires exact OFFLINE/collapse evidence. The kernel drops the modem to OFFLINE
# in response to boot=0, which the tests emulate by writing the subsystem state.
# The ADSP firmware needs rmt_storage serving the modem EFS before it boots, and
# rmt_storage must outlive the Q6: stopping it under a live modem restarts the
# whole system.
sh "$CONTROLLER" hardware-start audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" active
test -e "$TMP/init.rmt_storage.running"
if grep -q '^audio_bg_glink$\|^audio_hdmi$' "$TMP/modprobe.log"; then
    echo "audio start requested a module that cannot load on Beluga" >&2
    exit 1
fi
# pulseaudio's ExecCondition runs require-hardware as the session user, who
# cannot write the root-only boot control.
chmod 0444 "$BOLIDE_ADSP_BOOT_CONTROL"
sh "$CONTROLLER" require-hardware audio
chmod 0644 "$BOLIDE_ADSP_BOOT_CONTROL"

# StartUnit only queues the job: pulseaudio (Type=notify) is still activating
# when the call returns, and must be waited for rather than rolled back.
: > "$TMP/system-unit.bolide-hardware@audio.service.active"
rm -f "$TMP/activating-polls" "$TMP"/stop-state/user-*.stopped "$TEST_ROOT/reset-failed.log"
TEST_ACTIVATING_UNIT=pulseaudio.service TEST_ACTIVATING_POLLS=2 \
    sh "$CONTROLLER" start audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" active
assert_file "$TMP/activating-polls" 2
grep -qx 'pulseaudio.service' "$TEST_ROOT/reset-failed.log"
# ngfd is system-bus activated and independent of the audio bundle.
if grep -q 'ngfd' "$TMP/systemctl.log"; then
    echo "audio bundle must not start or stop ngfd" >&2
    exit 1
fi
rm -f "$TMP/activating-polls" "$TMP/system-unit.bolide-hardware@audio.service.active"
printf 'active\n' > "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state"
sh "$CONTROLLER" hardware-stop modem || true
test -e "$TMP/init.rmt_storage.running"
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state"
printf '0\n' > "$TMP/sys/adsp-rail"
printf '0\n' > "$TMP/sys/adsp-lock"
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
BOLIDE_ADSP_PIL_COLLAPSE_FILES="$TMP/sys/adsp-rail $TMP/sys/adsp-lock" \
    sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" inactive
test ! -e "$TMP/init.rmt_storage.running"
assert_file "$BOLIDE_ADSP_BOOT_CONTROL" 0
test -d "$BOLIDE_SYS_MODULE_ROOT/audio_q6"
if [ -e "$TMP/rmmod.log" ] && grep -q '^audio_' "$TMP/rmmod.log"; then
    echo "audio stop unloaded a module that hangs rmmod on Beluga" >&2
    exit 1
fi

# The resident modules make a restart a plain boot=1 write plus the modem wait.
sh "$CONTROLLER" hardware-start audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" active
test -e "$TMP/init.rmt_storage.running"
if sh "$CONTROLLER" hardware-stop audio; then
    echo "ONLINE ADSP was accepted as a degraded stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    modem-state-not-offline
test -e "$TMP/init.rmt_storage.running"

# A boot control that cannot be written leaves the PIL release unconfirmed.
sh "$CONTROLLER" hardware-start audio
rm -f "$BOLIDE_ADSP_BOOT_CONTROL"
mkdir "$BOLIDE_ADSP_BOOT_CONTROL"
if sh "$CONTROLLER" hardware-stop audio; then
    echo "unwritable ADSP boot control was accepted as a stop" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    adsp-pil-release-unconfirmed
test -e "$TMP/init.rmt_storage.running"
rmdir "$BOLIDE_ADSP_BOOT_CONTROL"
: > "$BOLIDE_ADSP_BOOT_CONTROL"

sh "$CONTROLLER" hardware-start audio
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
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

# A second stop reissues the write-only ADSP release control after the PIL is
# already released.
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
rm -rf "$BOLIDE_SYS_MODULE_ROOT"/audio_*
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
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
TEST_USER_BUS_FAILURES=2 sh "$CONTROLLER" stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded

# A terminal user manager proves there cannot be active user consumers.
sh "$CONTROLLER" hardware-start audio
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
TEST_USER_MANAGER_STATE=inactive \
    BOLIDE_USER_RUNTIME_DIR="$TMP/no-user-runtime" \
    sh "$CONTROLLER" stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/audio.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" degraded

# Status detects a held ADSP PIL without a recorded active unit, even when
# rmt_storage is gone and the stack is no longer fully live.
sh "$CONTROLLER" hardware-start audio
rm -f \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" \
    "$TMP/init.rmt_storage.running"
if sh "$CONTROLLER" hardware-status audio; then
    echo "held ADSP PIL reported healthy without an active unit" >&2
    exit 1
fi
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" faulted
grep -Fxq 'adsp-held-without-active-unit:inactive' \
    "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason"
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"

# Parking keeps the booted ADSP and the modem ONLINE after an audio stop: the
# boot=0 release leaves stale RPM votes that block VDD-min until reboot.
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR"/hardware-audio.* \
    "$BOLIDE_SUBSYSTEM_STATE_DIR"/hardware-modem.* "$TMP/init.rmt_storage.running"
: > "$BOLIDE_ADSP_BOOT_CONTROL"
export BOLIDE_AUDIO_PARK_ADSP=1
sh "$CONTROLLER" hardware-start audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" active
sh "$CONTROLLER" hardware-stop audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.reason" adsp-parked-online
assert_file "$BOLIDE_ADSP_BOOT_CONTROL" 1
test -e "$TMP/init.rmt_storage.running"
test "$(cat "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state")" = ONLINE
test ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.pil-released"
sh "$CONTROLLER" hardware-status audio
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" inactive
# A modem stop must not pull rmt_storage out from under the parked Q6.
sh "$CONTROLLER" hardware-stop modem
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-modem.reason" modem-parked-by-audio
test -e "$TMP/init.rmt_storage.running"
# Starting again reuses the booted ADSP without another boot=1 write.
if [ "$(id -u)" -ne 0 ]; then
    chmod 0444 "$BOLIDE_ADSP_BOOT_CONTROL"
fi
sh "$CONTROLLER" hardware-start audio
chmod 0644 "$BOLIDE_ADSP_BOOT_CONTROL"
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.state" active
test ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.parked"
# Without a booted modem there is nothing to park and the release path runs.
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"
sh "$CONTROLLER" hardware-stop audio
test ! -e "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-audio.parked"
assert_file "$BOLIDE_ADSP_BOOT_CONTROL" 0
unset BOLIDE_AUDIO_PARK_ADSP
rm -f "$BOLIDE_SUBSYSTEM_STATE_DIR"/hardware-audio.* \
    "$BOLIDE_SUBSYSTEM_STATE_DIR"/hardware-modem.* "$TMP/init.rmt_storage.running"
printf 'OFFLINE\n' > "$BOLIDE_MSM_SUBSYS_ROOT/subsys8/state"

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

# Every bundle must return from ExecStop before its hardware stop job can run,
# then status must verify the hardware result without trusting stale evidence.
ordered_stop_case()
{
    local subsystem=$1 hw_state=$2 hw_reason=$3 hw_unit=$4 want_rc=$5
    local want_state=$6 want_reason=$7 live=${8:-}
    local state_dir=$BOLIDE_SUBSYSTEM_STATE_DIR
    local before rc

    rm -f "$TMP"/stop-state/system-*.stopped "$TMP"/init.*.running
    printf 'active\n' > "$state_dir/hardware-$subsystem.state"
    printf 'stale\n' > "$state_dir/hardware-$subsystem.reason"
    : > "$TMP/system-unit.bolide-hardware@$subsystem.service.active"
    before=$(grep -c . "$TMP/systemctl.log" || true)
    sh "$CONTROLLER" stop-unit "$subsystem"
    if tail -n +"$((before + 1))" "$TMP/systemctl.log" |
        grep -Fxq "system:stop:bolide-hardware@$subsystem.service"; then
        echo "$subsystem ExecStop blocked on its own hardware stop" >&2
        exit 1
    fi
    if [ -e "$state_dir/hardware-$subsystem.state" ]; then
        echo "$subsystem stale hardware evidence survived ExecStop" >&2
        exit 1
    fi
    assert_file "$state_dir/$subsystem.state" stopping
    assert_file "$state_dir/$subsystem.reason" \
        'consumers-stopped;hardware-stop-pending'
    # Hardware ExecStop is still queued behind the subsystem unit.
    sh "$CONTROLLER" status "$subsystem" >/dev/null
    assert_file "$state_dir/$subsystem.state" stopping

    if [ -n "$hw_state" ]; then
        printf '%s\n' "$hw_state" > "$state_dir/hardware-$subsystem.state"
        printf '%s\n' "$hw_reason" > "$state_dir/hardware-$subsystem.reason"
    fi
    [ -z "$live" ] || : > "$TMP/init.$live.running"
    : > "$TMP/stop-state/system-bolide-subsystem@$subsystem.service.stopped"
    if [ "$hw_unit" = inactive ]; then
        rm -f "$TMP/system-unit.bolide-hardware@$subsystem.service.active"
    fi
    rc=0
    TEST_HARDWARE_UNIT_STATE=$([ "$hw_unit" = inactive ] || echo "$hw_unit") \
        sh "$CONTROLLER" hardware-status "$subsystem" || rc=$?
    [ "$rc" -eq "$want_rc" ] || {
        echo "$subsystem ordered stop rc=$rc, wanted $want_rc" >&2
        exit 1
    }
    assert_file "$state_dir/$subsystem.state" "$want_state"
    assert_file "$state_dir/$subsystem.reason" "$want_reason"
    rm -f "$TMP/system-unit.bolide-hardware@$subsystem.service.active"
}

COLLAPSE=collapse-evidence-unconfigured
for subsystem in bluetooth gnss; do
    ordered_stop_case $subsystem inactive stopped inactive 0 \
        inactive consumers-stopped-hardware-stopped
done
for subsystem in wifi bluetooth audio modem; do
    ordered_stop_case $subsystem degraded "$subsystem-$COLLAPSE" inactive 0 \
        degraded \
        "consumers-stopped;hardware-degraded:$subsystem-$COLLAPSE"
    ordered_stop_case $subsystem faulted "$subsystem-state-not-offline" \
        inactive 1 faulted \
        "hardware-faulted:$subsystem-state-not-offline"
    ordered_stop_case $subsystem degraded adsp-pending inactive 1 faulted \
        hardware-faulted:adsp-pending
done
for subsystem in wifi audio modem bluetooth gnss touch sensors; do
    # Hardware stop never ran: neither stale nor absent evidence is success.
    ordered_stop_case $subsystem '' '' inactive 1 faulted \
        "$([ "$subsystem" = sensors ] && echo hardware-stop-failed ||
            echo hardware-stop-state-missing)"
    # Hardware stop timed out while still recording "stopping".
    ordered_stop_case $subsystem stopping requested failed 1 faulted \
        hardware-stop-failed
done
ordered_stop_case bluetooth inactive stopped inactive 1 faulted \
    hardware-faulted:live-after-stop vendor.bluetooth-1-0
# The GNSS HAL still has to put the receiver to sleep, so it stays running.
ordered_stop_case gnss inactive stopped inactive 0 inactive \
    consumers-stopped-hardware-stopped gnss_service_becurx
# So a running HAL without an active unit is a stopped receiver, not a fault.
: > "$TMP/init.gnss_service_becurx.running"
sh "$CONTROLLER" hardware-status gnss
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/hardware-gnss.state" inactive

# A direct stop outside systemd has no ordered ExecStop, so it must run and
# verify the hardware stop before returning.
rm -f "$TMP"/stop-state/system-*.stopped
: > "$TMP/system-unit.bolide-hardware@gnss.service.active"
TEST_HARDWARE_STOP_STATE=inactive TEST_HARDWARE_STOP_REASON=stopped \
    sh "$CONTROLLER" stop gnss
grep -Fxq 'system:stop:bolide-hardware@gnss.service' "$TMP/systemctl.log"
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/gnss.state" inactive
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/gnss.reason" \
    consumers-stopped-hardware-stopped

# bolide-powerd gives up on a GPS workout only when told that the client or
# the receiver is missing, so that reason is part of the contract.
sh "$CONTROLLER" start gnss
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/gnss.state" degraded
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/gnss.reason" \
    gnss-provider-not-installed
: > "$BOLIDE_GNSS_DEVICE"
: > "$BOLIDE_GNSS_CLIENT"
chmod +x "$BOLIDE_GNSS_CLIENT"
sh "$CONTROLLER" start gnss
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/gnss.state" active
assert_file "$BOLIDE_SUBSYSTEM_STATE_DIR/gnss.reason" gnss-hal-ready
rm -f "$BOLIDE_GNSS_DEVICE" "$BOLIDE_GNSS_CLIENT"

# Re-asserting an unchanged state must not rewrite the state files or log a
# transition: status polls repeat the same state and each rewrite forks mv
# and logger.
cat > "$TMP/counting-logger" <<'LOGGER'
#!/bin/sh
printf '%s\n' "$*" >> "$TEST_ROOT/state-events.log"
LOGGER
chmod +x "$TMP/counting-logger"
: > "$TMP/state-events.log"
(
    STATE_DIR="$TMP/idempotent-state"
    LOGGER_BIN="$TMP/counting-logger"
    mkdir -p "$STATE_DIR"
    eval "$(sed -n '/^log_event()/,/^fail_state()/p' "$CONTROLLER" | sed '$d')"
    write_state demo active ready
    write_state demo active ready
    [ "$(wc -l < "$TMP/state-events.log")" -eq 1 ]
    inode=$(ls -i "$STATE_DIR/demo.state")
    write_state demo active ready
    [ "$inode" = "$(ls -i "$STATE_DIR/demo.state")" ]
    write_state demo active other
    write_state demo inactive other
    [ "$(wc -l < "$TMP/state-events.log")" -eq 3 ]
    [ "$(cat "$STATE_DIR/demo.state")" = inactive ]
    [ "$(cat "$STATE_DIR/demo.reason")" = other ]
    printf 'broken' > "$STATE_DIR/demo.reason"
    write_state demo inactive other
    [ "$(cat "$STATE_DIR/demo.reason")" = other ]
    [ "$(wc -l < "$TMP/state-events.log")" -eq 4 ]
)

echo "subsystemctl branch tests: ok"
