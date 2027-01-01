#!/bin/sh

set -u

PATH=/usr/bin:/usr/sbin:/bin:/sbin
STATE_DIR=${BOLIDE_SUBSYSTEM_STATE_DIR:-/run/bolide/subsystems}
CONFIG_FILE=${BOLIDE_SUBSYSTEM_CONFIG_FILE:-/etc/bolide/subsystems.conf}
USER_RUNTIME_DIR=/run/user/1000
USER_SERVICE_ENV=unix:path=/run/user/1000/bus
SYSTEMCTL_BIN=${BOLIDE_SYSTEMCTL_BIN:-/bin/systemctl}
BUSCTL_BIN=${BOLIDE_BUSCTL_BIN:-/usr/bin/busctl}
LOGGER_BIN=${BOLIDE_LOGGER_BIN:-logger}
GETPROP_BIN=${BOLIDE_GETPROP_BIN:-}
SETPROP_BIN=${BOLIDE_SETPROP_BIN:-}
MODPROBE_BIN=${BOLIDE_MODPROBE_BIN:-/sbin/modprobe}
RMMOD_BIN=${BOLIDE_RMMOD_BIN:-/sbin/rmmod}
BT_ADDRESS_BIN=${BOLIDE_BT_ADDRESS_BIN:-/usr/libexec/bolide-bt-address}
SYS_MODULE_ROOT=${BOLIDE_SYS_MODULE_ROOT:-/sys/module}
PLATFORM_DRIVERS_ROOT=${BOLIDE_PLATFORM_DRIVERS_ROOT:-/sys/bus/platform/drivers}
MSM_SUBSYS_ROOT=${BOLIDE_MSM_SUBSYS_ROOT:-/sys/bus/msm_subsys/devices}
WCNSS_CONTROL=${BOLIDE_WCNSS_CONTROL:-/dev/wcnss_wlan}
WCNSS_PIL_CONTROL=${BOLIDE_WCNSS_PIL_CONTROL:-/sys/kernel/boot_wcnss/boot}
WCNSS_PIL_READ_BIN=${BOLIDE_WCNSS_PIL_READ_BIN:-cat}
ADSP_BOOT_CONTROL=${BOLIDE_ADSP_BOOT_CONTROL:-/sys/kernel/boot_adsp/boot}
TOUCH_EASY_WAKE_FILE=${BOLIDE_TOUCH_EASY_WAKE_FILE:-}
TOUCH_SYSFS_TEST_ROOT=${BOLIDE_TOUCH_SYSFS_TEST_ROOT:-}
TOUCH_READ_BIN=${BOLIDE_TOUCH_READ_BIN:-cat}
TOUCH_WRITE_BIN=${BOLIDE_TOUCH_WRITE_BIN:-}
TOUCH_DISPLAY_SETTLE_SECONDS=${BOLIDE_TOUCH_DISPLAY_SETTLE_SECONDS:-0.1}
TOUCH_STOP_RETRY_ATTEMPTS=${BOLIDE_TOUCH_STOP_RETRY_ATTEMPTS:-12}
TOUCH_STOP_RETRY_DELAY_SECONDS=${BOLIDE_TOUCH_STOP_RETRY_DELAY_SECONDS:-0.1}
DBUS_SEND_BIN=${BOLIDE_DBUS_SEND_BIN:-dbus-send}
ANDROID_RESULT_DIR=/run/bolide/android
SYSTEMD_STOP_WAIT_SECONDS=${BOLIDE_SYSTEMD_STOP_WAIT_SECONDS:-30}
SYSTEMD_START_WAIT_SECONDS=${BOLIDE_SYSTEMD_START_WAIT_SECONDS:-30}
ANDROID_ONESHOT_WAIT_SECONDS=${BOLIDE_ANDROID_ONESHOT_WAIT_SECONDS:-30}
PIL_SETTLE_WAIT_SECONDS=${BOLIDE_PIL_SETTLE_WAIT_SECONDS:-30}
# Pronto opens its Bluetooth SMD channels only after the host NV download,
# about 4 s after the PIL boot; the HAL gives up on them after 2 s.
WCNSS_BT_SETTLE_SECONDS=${BOLIDE_WCNSS_BT_SETTLE_SECONDS:-8}
UPTIME_FILE=${BOLIDE_UPTIME_FILE:-/proc/uptime}
WCNSS_HOLD_UPTIME_FILE="$STATE_DIR/wcnss-hold.uptime"
WCNSS_PIL_RELEASE_MARKER="$STATE_DIR/hardware-wifi.pil-released"
ADSP_PIL_RELEASE_MARKER="$STATE_DIR/hardware-audio.pil-released"
ADSP_PARKED_MARKER="$STATE_DIR/hardware-audio.parked"
WCNSS_PARKED_MARKER="$STATE_DIR/hardware-wifi.parked"

if [ -r "$CONFIG_FILE" ]; then
    . "$CONFIG_FILE"
fi

# Leave the ADSP and modem Q6 booted and idle after an audio stop instead of
# releasing them (see audio_modules_unload). 0 keeps the release behaviour.
AUDIO_PARK_ADSP=${BOLIDE_AUDIO_PARK_ADSP:-0}
# Likewise leave the wcnss (Wi-Fi/Bluetooth) core booted and idle after the
# last consumer stops instead of writing boot=0.
WCNSS_PARK=${BOLIDE_WCNSS_PARK:-0}
BOLIDE_BT_CONFIG_SERVICE=${BOLIDE_BT_CONFIG_SERVICE:-config_bt_addr}
BOLIDE_BT_SETUP_SERVICE=${BOLIDE_BT_SETUP_SERVICE:-config_bluetooth}
BOLIDE_BT_HAL_SERVICE=${BOLIDE_BT_HAL_SERVICE:-vendor.bluetooth-1-0}
BOLIDE_GNSS_HAL_SERVICE=${BOLIDE_GNSS_HAL_SERVICE:-gnss_service_becurx}
BOLIDE_SENSOR_DAEMON_SERVICE=${BOLIDE_SENSOR_DAEMON_SERVICE:-deamonserver}
BOLIDE_SENSOR_HAL_SERVICE=${BOLIDE_SENSOR_HAL_SERVICE:-vendor.sensors-hal-1-0}
SENSOR_DATA_DEVICE=${BOLIDE_SENSOR_DATA_DEVICE:-/dev/snshub_data}
SENSOR_BATCH_DEVICE=${BOLIDE_SENSOR_BATCH_DEVICE:-/dev/sns_batch}
SENSOR_CONTROL_DEVICE=${BOLIDE_SENSOR_CONTROL_DEVICE:-/dev/std_sns}
BOLIDE_RMT_STORAGE_SERVICE=${BOLIDE_RMT_STORAGE_SERVICE:-rmt_storage}
GNSS_DEVICE=${BOLIDE_GNSS_DEVICE:-/dev/gps_data}
GNSS_CLIENT=${BOLIDE_GNSS_CLIENT:-/usr/bin/bolide-gnss}
ANDROID_RESULT_DIR=${BOLIDE_ANDROID_RESULT_DIR:-$ANDROID_RESULT_DIR}
USER_RUNTIME_DIR=${BOLIDE_USER_RUNTIME_DIR:-$USER_RUNTIME_DIR}
USER_SERVICE_ENV=${BOLIDE_USER_SERVICE_ENV:-$USER_SERVICE_ENV}
MSM_SUBSYS_ROOT=${BOLIDE_MSM_SUBSYS_ROOT:-$MSM_SUBSYS_ROOT}
PLATFORM_DRIVERS_ROOT=${BOLIDE_PLATFORM_DRIVERS_ROOT:-$PLATFORM_DRIVERS_ROOT}
PIL_COLLAPSE_ROOT=${BOLIDE_PIL_COLLAPSE_ROOT:-/sys}
WCNSS_CONTROL=${BOLIDE_WCNSS_CONTROL:-$WCNSS_CONTROL}
WCNSS_PIL_CONTROL=${BOLIDE_WCNSS_PIL_CONTROL:-$WCNSS_PIL_CONTROL}
WCNSS_PIL_READ_BIN=${BOLIDE_WCNSS_PIL_READ_BIN:-$WCNSS_PIL_READ_BIN}
WCNSS_BT_SETTLE_SECONDS=${BOLIDE_WCNSS_BT_SETTLE_SECONDS:-$WCNSS_BT_SETTLE_SECONDS}
UPTIME_FILE=${BOLIDE_UPTIME_FILE:-$UPTIME_FILE}
ADSP_BOOT_CONTROL=${BOLIDE_ADSP_BOOT_CONTROL:-$ADSP_BOOT_CONTROL}
TOUCH_EASY_WAKE_FILE=${BOLIDE_TOUCH_EASY_WAKE_FILE:-$TOUCH_EASY_WAKE_FILE}
TOUCH_SYSFS_TEST_ROOT=${BOLIDE_TOUCH_SYSFS_TEST_ROOT:-$TOUCH_SYSFS_TEST_ROOT}
TOUCH_READ_BIN=${BOLIDE_TOUCH_READ_BIN:-$TOUCH_READ_BIN}
TOUCH_WRITE_BIN=${BOLIDE_TOUCH_WRITE_BIN:-$TOUCH_WRITE_BIN}
TOUCH_DISPLAY_SETTLE_SECONDS=${BOLIDE_TOUCH_DISPLAY_SETTLE_SECONDS:-$TOUCH_DISPLAY_SETTLE_SECONDS}
TOUCH_STOP_RETRY_ATTEMPTS=${BOLIDE_TOUCH_STOP_RETRY_ATTEMPTS:-$TOUCH_STOP_RETRY_ATTEMPTS}
TOUCH_STOP_RETRY_DELAY_SECONDS=${BOLIDE_TOUCH_STOP_RETRY_DELAY_SECONDS:-$TOUCH_STOP_RETRY_DELAY_SECONDS}
WCNSS_PIL_COLLAPSE_FILES=${BOLIDE_WCNSS_PIL_COLLAPSE_FILES:-}
ADSP_PIL_COLLAPSE_FILES=${BOLIDE_ADSP_PIL_COLLAPSE_FILES:-}
MODEM_PIL_COLLAPSE_FILES=${BOLIDE_MODEM_PIL_COLLAPSE_FILES:-}
WCNSS_PIL_RELEASE_CONTROL_OK=0
ADSP_PIL_RELEASE_CONTROL_OK=0

# The stock init.rc list also names audio_bg_glink (not built for Beluga) and
# audio_hdmi (needs CONFIG_MSM_EXT_DISPLAY, which the watch does not have).
# Neither can load, and a failing `modprobe -a` made audio start impossible.
AUDIO_MODULES="\
audio_apr audio_wglink audio_q6_notifier audio_adsp_loader \
audio_q6 audio_usf audio_pinctrl_wcd audio_swr audio_wcd_core \
audio_swr_ctrl audio_platform audio_stub audio_digital_cdc \
audio_wcd9xxx audio_mbhc audio_wcd_cpe audio_machine_msm8909 \
audio_machine_msm8909_bg audio_tfa98xx"

mkdir -p "$STATE_DIR"

log_event()
{
    local level=$1
    local subsystem=$2
    local event=$3
    local reason=${4:-}
    # journald stores warning and above only.
    "$LOGGER_BIN" -t bolide-subsystem -p "user.$level" \
        "$level subsystem=$subsystem event=$event reason=$reason"
}

state_unchanged()
{
    local state_file="$STATE_DIR/$1.state"
    local reason_file="$STATE_DIR/$1.reason"
    local current_value current_reason

    [ -f "$state_file" ] && [ -f "$reason_file" ] || return 1
    IFS= read -r current_value < "$state_file" || return 1
    IFS= read -r current_reason < "$reason_file" || return 1
    [ "$current_value" = "$2" ] && [ "$current_reason" = "$3" ]
}

write_state()
{
    local subsystem=$1
    local value=$2
    local reason=${3:-}
    local tmp="$STATE_DIR/.${subsystem}.$$"

    # status polls re-assert the same state; skip the rewrite and the
    # logger/mv forks when nothing changed.
    state_unchanged "$subsystem" "$value" "$reason" && return 0

    printf '%s\n' "$value" > "$tmp.state"
    printf '%s\n' "$reason" > "$tmp.reason"
    mv "$tmp.state" "$STATE_DIR/$subsystem.state"
    mv "$tmp.reason" "$STATE_DIR/$subsystem.reason"
    log_event info "$subsystem" "state-$value" "$reason"
}

fail_state()
{
    local subsystem=$1
    local reason=$2
    write_state "$subsystem" faulted "$reason"
    log_event err "$subsystem" failed "$reason"
    return 1
}

valid_subsystem()
{
    case "$1" in
        wifi|bluetooth|audio|modem|gnss|sensors|touch) return 0 ;;
        *) return 1 ;;
    esac
}

find_property_tool()
{
    local tool=$1
    case "$tool:$GETPROP_BIN:$SETPROP_BIN" in
        getprop:?*|getprop:?*:?*)
            if [ -x "$GETPROP_BIN" ]; then
                printf '%s\n' "$GETPROP_BIN"
                return 0
            fi
            ;;
        setprop:*:?*)
            if [ -x "$SETPROP_BIN" ]; then
                printf '%s\n' "$SETPROP_BIN"
                return 0
            fi
            ;;
    esac
    if command -v "$tool" >/dev/null 2>&1; then
        command -v "$tool"
    elif [ -x "/system/bin/$tool" ]; then
        printf '%s\n' "/system/bin/$tool"
    else
        return 1
    fi
}

android_getprop()
{
    local name=$1
    local tool
    tool=$(find_property_tool getprop) || return 1
    "$tool" "init.svc.$name"
}

android_ctl()
{
    local action=$1
    local name=$2
    local tool
    tool=$(find_property_tool setprop) || return 1
    "$tool" "ctl.$action" "$name"
}

android_wait_running()
{
    local name=$1
    local timeout=${2:-20}
    local i=0
    local state
    while [ "$i" -lt "$timeout" ]; do
        state=$(android_getprop "$name" 2>/dev/null || printf unknown)
        if [ "$state" = running ]; then
            return 0
        fi
        i=$((i + 1))
        sleep 1
    done
    log_event err "android-$name" start-timeout "$(android_getprop "$name" 2>/dev/null || printf unknown)"
    return 1
}

android_start_once()
{
    local name=$1
    local marker="$ANDROID_RESULT_DIR/$name.result"
    local remaining=$ANDROID_ONESHOT_WAIT_SECONDS
    local result
    mkdir -p "$ANDROID_RESULT_DIR"
    rm -f "$marker"
    android_ctl start "$name" || return 1
    while [ "$remaining" -gt 0 ]; do
        if [ -r "$marker" ]; then
            result=$(cat "$marker")
            case "$result" in
                success)
                    log_event info "android-$name" completed success
                    return 0
                    ;;
                failure:*)
                    log_event err "android-$name" completed "$result"
                    return 1
                    ;;
                *)
                    log_event err "android-$name" invalid-result "$result"
                    return 1
                    ;;
            esac
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    log_event err "android-$name" completion-timeout marker-missing
    return 1
}

android_start()
{
    local name=$1
    android_ctl start "$name" || return 1
    android_wait_running "$name" 30
}

android_stop()
{
    local name=$1
    local state
    local i
    state=$(android_getprop "$name" 2>/dev/null || printf stopped)
    if [ "$state" = stopped ] || [ -z "$state" ]; then
        return 0
    fi
    android_ctl stop "$name" || return 1
    i=0
    while [ "$i" -lt 20 ]; do
        state=$(android_getprop "$name" 2>/dev/null || printf stopped)
        if [ "$state" = stopped ] || [ -z "$state" ]; then
            return 0
        fi
        i=$((i + 1))
        sleep 1
    done
    return 1
}

android_service_running()
{
    local name=$1
    [ "$(android_getprop "$name" 2>/dev/null || printf unknown)" = running ]
}

sensor_stack_stopped()
{
    local name state
    for name in "$BOLIDE_SENSOR_HAL_SERVICE" "$BOLIDE_SENSOR_DAEMON_SERVICE"; do
        state=$(android_getprop "$name" 2>/dev/null) || return 1
        if [ "$state" != stopped ]; then
            [ -z "$state" ] && [ "${1:-}" = allow-unstarted ] || return 1
        fi
    done
}

sensor_device_permissions_ready()
{
    [ -e "$SENSOR_DATA_DEVICE" ] &&
        [ "$(stat -c %a "$SENSOR_DATA_DEVICE" 2>/dev/null || printf missing)" = 664 ] &&
        [ -e "$SENSOR_BATCH_DEVICE" ] &&
        [ "$(stat -c %a "$SENSOR_BATCH_DEVICE" 2>/dev/null || printf missing)" = 664 ] &&
        [ -e "$SENSOR_CONTROL_DEVICE" ] &&
        [ "$(stat -c %a "$SENSOR_CONTROL_DEVICE" 2>/dev/null || printf missing)" = 777 ]
}

prepare_sensor_device_permissions()
{
    [ -e "$SENSOR_DATA_DEVICE" ] &&
        [ -e "$SENSOR_BATCH_DEVICE" ] &&
        [ -e "$SENSOR_CONTROL_DEVICE" ] || return 1
    chmod 0664 "$SENSOR_DATA_DEVICE" "$SENSOR_BATCH_DEVICE" &&
        chmod 0777 "$SENSOR_CONTROL_DEVICE" &&
        sensor_device_permissions_ready
}

module_loaded()
{
    local module=$1
    [ -d "$SYS_MODULE_ROOT/$module" ]
}

resolve_touch_easy_wake_file()
{
    local driver_root
    local device
    local resolved_device
    local candidate
    local resolved_candidate
    local count=0

    if [ -n "$TOUCH_SYSFS_TEST_ROOT" ]; then
        driver_root=$(readlink -f "$TOUCH_SYSFS_TEST_ROOT" 2>/dev/null) || {
            TOUCH_FAULT_REASON=touch-test-driver-root-invalid
            return 1
        }
        driver_root="$driver_root/cyttsp5_i2c_adapter"
    else
        driver_root=/sys/bus/i2c/drivers/cyttsp5_i2c_adapter
    fi

    [ -d "$driver_root" ] || {
        TOUCH_FAULT_REASON=touch-driver-missing
        return 1
    }
    for device in "$driver_root"/*; do
        [ -e "$device/easy_wakeup_enable" ] || continue
        count=$((count + 1))
        TOUCH_TOUCH_DEVICE=$device
    done
    if [ "$count" -ne 1 ]; then
        if [ "$count" -eq 0 ]; then
            TOUCH_FAULT_REASON=touch-node-missing
        else
            TOUCH_FAULT_REASON=touch-node-ambiguous
        fi
        return 1
    fi

    resolved_device=$(readlink -f "$TOUCH_TOUCH_DEVICE" 2>/dev/null) || {
        TOUCH_FAULT_REASON=touch-device-unresolvable
        return 1
    }
    if [ -z "$TOUCH_SYSFS_TEST_ROOT" ]; then
        case "$resolved_device" in
            /sys/devices/*) ;;
            *)
                TOUCH_FAULT_REASON=touch-node-outside-allowlist
                return 1
                ;;
        esac
    fi
    if [ ! -r "$TOUCH_TOUCH_DEVICE/uevent" ] ||
        ! grep -Fxq 'DRIVER=cyttsp5_i2c_adapter' \
            "$TOUCH_TOUCH_DEVICE/uevent"; then
        TOUCH_FAULT_REASON=touch-driver-uevent-mismatch
        return 1
    fi

    candidate=${TOUCH_EASY_WAKE_FILE:-$TOUCH_TOUCH_DEVICE/easy_wakeup_enable}
    resolved_candidate=$(readlink -f "$candidate" 2>/dev/null) || {
        TOUCH_FAULT_REASON=touch-node-missing
        return 1
    }
    if [ "$resolved_candidate" != \
        "$(readlink -f "$TOUCH_TOUCH_DEVICE/easy_wakeup_enable")" ]; then
        TOUCH_FAULT_REASON=touch-node-outside-allowlist
        return 1
    fi
    if [ ! -f "$resolved_candidate" ] ||
        [ ! -e "$TOUCH_TOUCH_DEVICE/easy_wakeup_gesture" ] ||
        [ ! -e "$TOUCH_TOUCH_DEVICE/sleep_status" ]; then
        TOUCH_FAULT_REASON=touch-required-attribute-missing
        return 1
    fi

    TOUCH_EASY_WAKE_RESOLVED=$resolved_candidate
    TOUCH_EASY_WAKE_GESTURE="$TOUCH_TOUCH_DEVICE/easy_wakeup_gesture"
    TOUCH_SLEEP_STATUS="$TOUCH_TOUCH_DEVICE/sleep_status"
}

touch_display_on()
{
    "$DBUS_SEND_BIN" --system --print-reply --reply-timeout=3000 \
        --dest=org.bolideos.powerd \
        /org/bolideos/powerd \
        org.bolideos.powerd.ProfileManager.GetDisplayState 2>/dev/null |
        grep -q '"display_on":true'
}

touch_wait_display_on()
{
    local attempt=0
    while [ "$attempt" -lt "$TOUCH_STOP_RETRY_ATTEMPTS" ]; do
        if touch_display_on; then
            sleep "$TOUCH_DISPLAY_SETTLE_SECONDS"
            touch_display_on && return 0
        fi
        attempt=$((attempt + 1))
        sleep "$TOUCH_STOP_RETRY_DELAY_SECONDS"
    done
    return 1
}

touch_prepare_write()
{
    local settle_on=$1
    local sleep_status

    if [ "$settle_on" -eq 0 ]; then
        return 0
    fi
    touch_wait_display_on || {
        TOUCH_FAULT_REASON=touch-display-must-be-on
        return 1
    }
    local attempt=0
    while [ "$attempt" -lt "$TOUCH_STOP_RETRY_ATTEMPTS" ]; do
        sleep_status=$("$TOUCH_READ_BIN" \
            "$TOUCH_SLEEP_STATUS" 2>/dev/null) || {
            TOUCH_FAULT_REASON=touch-sleep-status-read-failed
            return 1
        }
        case "$sleep_status" in
            on) return 0 ;;
            off) ;;
            *)
                TOUCH_FAULT_REASON=touch-sleep-status-invalid
                return 1
                ;;
        esac
        attempt=$((attempt + 1))
        sleep "$TOUCH_STOP_RETRY_DELAY_SECONDS"
    done
    TOUCH_FAULT_REASON=touch-device-still-asleep-after-display-on
    return 1
}

touch_easy_wake_set()
{
    local wanted=$1
    local actual
    local attempt

    if ! resolve_touch_easy_wake_file; then
        return 1
    fi
    if ! touch_easy_wake_gesture_valid; then
        TOUCH_FAULT_REASON=touch-easy-wake-gesture-not-one
        return 1
    fi
    if [ "$wanted" = 0 ]; then
        attempt=0
        while [ "$attempt" -lt "$TOUCH_STOP_RETRY_ATTEMPTS" ]; do
            actual=$("$TOUCH_READ_BIN" \
                "$TOUCH_EASY_WAKE_RESOLVED" 2>/dev/null) || actual=
            if [ "$actual" = 0 ]; then
                return 0
            fi
            if [ -r "$TOUCH_EASY_WAKE_RESOLVED" ] &&
                [ -w "$TOUCH_EASY_WAKE_RESOLVED" ]; then
                if [ -n "$TOUCH_WRITE_BIN" ]; then
                    "$TOUCH_WRITE_BIN" "$TOUCH_EASY_WAKE_RESOLVED" 0 \
                        >/dev/null 2>&1
                else
                    printf '0\n' > "$TOUCH_EASY_WAKE_RESOLVED" \
                        2>/dev/null
                fi
                actual=$("$TOUCH_READ_BIN" \
                    "$TOUCH_EASY_WAKE_RESOLVED" 2>/dev/null) || actual=
                if [ "$actual" = 0 ]; then
                    return 0
                fi
            fi
            attempt=$((attempt + 1))
            sleep "$TOUCH_STOP_RETRY_DELAY_SECONDS"
        done
        if [ -n "$actual" ]; then
            TOUCH_FAULT_REASON=touch-readback-mismatch
        else
            TOUCH_FAULT_REASON=touch-write-retryable-fault
        fi
        return 1
    fi
    if ! touch_prepare_write 1; then
        return 1
    fi
    if [ ! -r "$TOUCH_EASY_WAKE_RESOLVED" ] ||
        [ ! -w "$TOUCH_EASY_WAKE_RESOLVED" ]; then
        TOUCH_FAULT_REASON=touch-node-not-readable-writable
        return 1
    fi
    if [ -n "$TOUCH_WRITE_BIN" ]; then
        "$TOUCH_WRITE_BIN" "$TOUCH_EASY_WAKE_RESOLVED" "$wanted" || {
            TOUCH_FAULT_REASON=touch-write-retryable-fault
            return 1
        }
    else
        printf '%s\n' "$wanted" > "$TOUCH_EASY_WAKE_RESOLVED" || {
            TOUCH_FAULT_REASON=touch-write-retryable-fault
            return 1
        }
    fi
    actual=$("$TOUCH_READ_BIN" "$TOUCH_EASY_WAKE_RESOLVED" 2>/dev/null) || {
        TOUCH_FAULT_REASON=touch-read-failed
        return 1
    }
    if [ "$actual" != "$wanted" ]; then
        TOUCH_FAULT_REASON=touch-readback-mismatch
        return 1
    fi
    if ! touch_display_on; then
        TOUCH_FAULT_REASON=touch-display-blanked-during-write
        return 1
    fi
}

touch_easy_wake_gesture_valid()
{
    local gesture
    gesture=$("$TOUCH_READ_BIN" "$TOUCH_EASY_WAKE_GESTURE" 2>/dev/null) ||
        return 1
    if [ -n "$TOUCH_SYSFS_TEST_ROOT" ]; then
        case "$gesture" in
            0x01|1) return 0 ;;
            *) return 1 ;;
        esac
    fi
    [ "$gesture" = 0x01 ]
}

touch_easy_wake_live()
{
    resolve_touch_easy_wake_file &&
        touch_easy_wake_gesture_valid &&
        [ "$("$TOUCH_READ_BIN" "$TOUCH_EASY_WAKE_RESOLVED" 2>/dev/null)" = 1 ]
}

touch_easy_wake_stopped()
{
    resolve_touch_easy_wake_file &&
        touch_easy_wake_gesture_valid &&
        [ "$("$TOUCH_READ_BIN" "$TOUCH_EASY_WAKE_RESOLVED" 2>/dev/null)" = 0 ]
}

subsystem_state_file()
{
    local wanted=$1
    local device
    local name

    for device in "$MSM_SUBSYS_ROOT"/subsys*; do
        [ -r "$device/name" ] || continue
        name=$(cat "$device/name" 2>/dev/null) || continue
        if [ "$name" = "$wanted" ]; then
            printf '%s/state\n' "$device"
            return 0
        fi
    done
    return 1
}

subsystem_state()
{
    local wanted=$1
    local state_file

    state_file=$(subsystem_state_file "$wanted") ||
        return 1
    [ -r "$state_file" ] || return 1
    cat "$state_file"
}

wait_subsystem_state()
{
    local wanted=$1
    local expected=$2
    local remaining=$PIL_SETTLE_WAIT_SECONDS
    local state

    while [ "$remaining" -gt 0 ]; do
        state=$(subsystem_state "$wanted" 2>/dev/null || printf unavailable)
        if [ "$state" = "$expected" ]; then
            return 0
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    log_event err "$wanted" state-timeout \
        "expected=$expected actual=$(subsystem_state "$wanted" 2>/dev/null || printf unavailable)"
    return 1
}

uptime_seconds()
{
    local up
    read -r up _ < "$UPTIME_FILE" || return 1
    printf '%s\n' "${up%%.*}"
}

# Wi-Fi and Bluetooth share one wcnss PIL control reference. Record when a
# fresh hold started so Bluetooth can wait out the NV download.
wcnss_pil_hold()
{
    local current
    [ -w "$WCNSS_PIL_CONTROL" ] || return 2
    current=$("$WCNSS_PIL_READ_BIN" "$WCNSS_PIL_CONTROL" 2>/dev/null ||
        printf unknown)
    printf '1\n' > "$WCNSS_PIL_CONTROL" || return 1
    if [ "$current" != 1 ]; then
        uptime_seconds > "$WCNSS_HOLD_UPTIME_FILE" 2>/dev/null ||
            rm -f "$WCNSS_HOLD_UPTIME_FILE"
    fi
}

wcnss_wait_nv_download()
{
    local hold now
    [ -r "$WCNSS_HOLD_UPTIME_FILE" ] || return 0
    hold=$(cat "$WCNSS_HOLD_UPTIME_FILE" 2>/dev/null) || return 0
    case "$hold" in
        ''|*[!0-9]*) return 0 ;;
    esac
    while now=$(uptime_seconds) &&
        [ $((now - hold)) -lt "$WCNSS_BT_SETTLE_SECONDS" ]; do
        sleep 1
    done
}

# True while the last consumer stop left wcnss booted and idle.
wcnss_parked()
{
    [ -e "$WCNSS_PARKED_MARKER" ] &&
        [ "$(subsystem_state wcnss 2>/dev/null || printf unavailable)" = ONLINE ]
}

# The boot=0 release leaves stale RPM votes that block VDD-min until reboot,
# like the modem one. With WCNSS_PARK the reference is kept instead, and the
# hold timestamp stays so a quick restart still waits out the NV download.
wcnss_pil_release()
{
    local subsystem=$1
    local consumer_seen=$2
    if [ "$WCNSS_PARK" = 1 ] && [ -w "$WCNSS_PIL_CONTROL" ] &&
        [ "$(subsystem_state wcnss 2>/dev/null || printf unavailable)" = ONLINE ]; then
        if : > "$WCNSS_PARKED_MARKER"; then
            rm -f "$WCNSS_PIL_RELEASE_MARKER"
            log_event info "$subsystem" wcnss-parked-online
            return 0
        fi
        log_event err "$subsystem" wcnss-park-marker-failed \
            "$WCNSS_PARKED_MARKER"
    fi
    rm -f "$WCNSS_HOLD_UPTIME_FILE" "$WCNSS_PARKED_MARKER"
    if [ -w "$WCNSS_PIL_CONTROL" ]; then
        printf '0\n' > "$WCNSS_PIL_CONTROL" || return 1
        if : > "$WCNSS_PIL_RELEASE_MARKER"; then
            WCNSS_PIL_RELEASE_CONTROL_OK=1
        else
            log_event err "$subsystem" wcnss-pil-release-marker-failed \
                "$WCNSS_PIL_RELEASE_MARKER"
            return 1
        fi
    elif [ -r "$WCNSS_PIL_RELEASE_MARKER" ]; then
        :
    elif [ "$consumer_seen" -eq 0 ]; then
        if ! printf 'never-started\n' > "$WCNSS_PIL_RELEASE_MARKER"; then
            log_event err "$subsystem" wcnss-never-started-marker-failed \
                "$WCNSS_PIL_RELEASE_MARKER"
            return 1
        fi
        WCNSS_PIL_RELEASE_CONTROL_OK=1
    else
        log_event err "$subsystem" wcnss-pil-control-missing \
            "$WCNSS_PIL_CONTROL"
        return 1
    fi
}

bluetooth_start_rollback()
{
    android_stop "$BOLIDE_BT_HAL_SERVICE" || true
    module_loaded wlan || wcnss_pil_release bluetooth 1 || true
}

# True while a stop left the ADSP booted and the modem ONLINE and idle.
audio_parked()
{
    [ -e "$ADSP_PARKED_MARKER" ] &&
        [ "$(subsystem_state modem 2>/dev/null || printf unavailable)" = ONLINE ]
}

audio_hardware_live()
{
    local module
    audio_parked && return 1
    for module in $AUDIO_MODULES; do
        module_loaded "$module" || return 1
    done
    # require-hardware runs this as the session user (pulseaudio ExecCondition),
    # and the boot control is root-only, so test existence rather than write access.
    [ -e "$ADSP_BOOT_CONTROL" ] &&
        android_service_running "$BOLIDE_RMT_STORAGE_SERVICE" &&
        [ "$(subsystem_state modem 2>/dev/null || printf unavailable)" = ONLINE ]
}

# The ADSP shares the modem Q6. Its firmware waits for rmt_storage to serve the
# modem EFS before it opens the APR channel, so booting it without rmt_storage
# leaves the sound card probe deferred forever (apr_tal open timeout).
# rmt_storage must stay up while the Q6 runs: its loss is a modem crash and the
# subsystem restart level is SYSTEM. It is only stopped once modem is OFFLINE
# and no modem bundle wants it.
audio_rmt_storage_release()
{
    [ "$(cat "$STATE_DIR/hardware-modem.state" 2>/dev/null || true)" = active ] &&
        return 0
    audio_parked && return 0
    wait_subsystem_state modem OFFLINE || return 1
    android_stop "$BOLIDE_RMT_STORAGE_SERVICE"
}

# True while the ADSP loader's boot reference may still hold the modem PIL: the
# loader is resident, no boot=0 release has been recorded since the last start,
# and the modem is not OFFLINE. Stopping rmt_storage under it crashes the modem
# and restarts the whole system (restart_level=SYSTEM).
audio_pil_held()
{
    local state

    module_loaded audio_adsp_loader || return 1
    audio_parked && return 0
    [ -r "$ADSP_PIL_RELEASE_MARKER" ] && return 1
    state=$(subsystem_state modem 2>/dev/null) || return 1
    [ "$state" != OFFLINE ]
}

audio_module_load_safe()
{
    local driver

    module_loaded audio_apr && return 0

    for driver in apr_audio_svc apr_voice_svc; do
        if [ -d "$PLATFORM_DRIVERS_ROOT/$driver" ]; then
            log_event err audio module-reload-blocked \
                "$driver-registered-without-audio_apr"
            return 1
        fi
    done
}

modem_hardware_live()
{
    android_service_running "$BOLIDE_RMT_STORAGE_SERVICE" &&
        [ "$(subsystem_state modem 2>/dev/null || printf unavailable)" = ONLINE ]
}

hardware_live()
{
    local subsystem=$1
    case "$subsystem" in
        wifi)
            module_loaded wlan &&
                [ -r "$WCNSS_PIL_CONTROL" ] &&
                [ "$("$WCNSS_PIL_READ_BIN" "$WCNSS_PIL_CONTROL" 2>/dev/null)" = 1 ] &&
                [ "$(subsystem_state wcnss 2>/dev/null || printf unavailable)" = ONLINE ]
            ;;
        bluetooth)
            android_service_running "$BOLIDE_BT_HAL_SERVICE"
            ;;
        audio)
            audio_hardware_live
            ;;
        modem)
            modem_hardware_live
            ;;
        gnss)
            android_service_running "$BOLIDE_GNSS_HAL_SERVICE"
            ;;
        sensors)
            android_service_running "$BOLIDE_SENSOR_DAEMON_SERVICE" &&
                android_service_running "$BOLIDE_SENSOR_HAL_SERVICE" &&
                sensor_device_permissions_ready
            ;;
        touch)
            touch_easy_wake_live
            ;;
        *)
            return 2
            ;;
    esac
}

system_terminal()
{
    local unit=$1
    local remaining=$SYSTEMD_STOP_WAIT_SECONDS
    local state
    while [ "$remaining" -gt 0 ]; do
        state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$unit" 2>/dev/null) ||
            return 1
        case "$state" in
            inactive|failed) return 0 ;;
        esac
        sleep 1
        remaining=$((remaining - 1))
    done
    log_event err "$unit" stop-timeout "state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$unit" 2>/dev/null || printf unknown)"
    return 1
}

system_user_state()
{
    "$SYSTEMCTL_BIN" show -p ActiveState --value user@1000.service 2>/dev/null
}

user_terminal()
{
    local unit=$1
    local remaining=$SYSTEMD_STOP_WAIT_SECONDS
    local state
    local manager_state
    while [ "$remaining" -gt 0 ]; do
        if state=$(user_systemctl show -p ActiveState --value "$unit" 2>/dev/null); then
            case "$state" in
                inactive|failed) return 0 ;;
            esac
        elif manager_state=$(system_user_state 2>/dev/null); then
            case "$manager_state" in
                inactive|failed) return 0 ;;
            esac
        fi
        if [ "${2:-0}" -eq 1 ]; then
            user_systemctl stop --no-block "$unit" >/dev/null 2>&1 || true
        fi
        sleep 1
        remaining=$((remaining - 1))
    done
    log_event err "$unit" user-stop-timeout "state=$(user_systemctl show -p ActiveState --value "$unit" 2>/dev/null || printf unknown)"
    return 1
}

system_start()
{
    local unit=$1
    "$SYSTEMCTL_BIN" start "$unit" || return 1
    "$SYSTEMCTL_BIN" is-active --quiet "$unit"
}

# The consumer units are StopWhenUnneeded. Starting one alone leaves it without
# a dependent, so systemd stops it again at once. Start the whole chain in one
# transaction so the lower unit is pulled in by the higher one.
system_start_chain()
{
    local unit
    "$SYSTEMCTL_BIN" start "$@" || return 1
    for unit do
        "$SYSTEMCTL_BIN" is-active --quiet "$unit" || return 1
    done
}

system_stop()
{
    local unit=$1
    "$SYSTEMCTL_BIN" stop --no-block "$unit" || true
    system_terminal "$unit"
}

user_unit_path()
{
    local unit=$1
    "$BUSCTL_BIN" --address="$USER_SERVICE_ENV" --user call \
        org.freedesktop.systemd1 \
        /org/freedesktop/systemd1 \
        org.freedesktop.systemd1.Manager \
        LoadUnit s "$unit" 2>/dev/null |
        sed -n 's/^o "\([^"]*\)"$/\1/p'
}

user_unit_state()
{
    local unit=$1
    local path
    path=$(user_unit_path "$unit") || return 1
    [ -n "$path" ] || return 1
    "$BUSCTL_BIN" --address="$USER_SERVICE_ENV" --user get-property \
        org.freedesktop.systemd1 "$path" \
        org.freedesktop.systemd1.Unit ActiveState 2>/dev/null |
        sed -n 's/^s "\([^"]*\)"$/\1/p'
}

user_systemctl()
{
    local command=${1:-}
    local unit
    if [ ! -e "$USER_RUNTIME_DIR" ]; then
        log_event err user-manager unavailable "$USER_RUNTIME_DIR"
        return 1
    fi
    case "$command" in
        start|stop)
            shift
            [ "${1:-}" = "--no-block" ] && shift
            unit=${1:-}
            [ -n "$unit" ] || return 1
            if [ "$command" = start ]; then
                "$BUSCTL_BIN" --address="$USER_SERVICE_ENV" --user call \
                    org.freedesktop.systemd1 \
                    /org/freedesktop/systemd1 \
                    org.freedesktop.systemd1.Manager \
                    StartUnit ss "$unit" replace >/dev/null 2>&1
            else
                "$BUSCTL_BIN" --address="$USER_SERVICE_ENV" --user call \
                    org.freedesktop.systemd1 \
                    /org/freedesktop/systemd1 \
                    org.freedesktop.systemd1.Manager \
                    StopUnit ss "$unit" replace >/dev/null 2>&1
            fi
            ;;
        is-active)
            shift
            [ "${1:-}" = "--quiet" ] && shift
            [ "$(user_unit_state "${1:-}" 2>/dev/null)" = active ]
            ;;
        show)
            shift
            unit=
            for argument do unit=$argument; done
            user_unit_state "$unit"
            ;;
        *)
            return 1
            ;;
    esac
}

user_start()
{
    local unit=$1
    local remaining=$SYSTEMD_START_WAIT_SECONDS
    local state

    # A consumer that crashed on its last stop stays failed, and the poll below
    # would read that stale state as a failed start.
    "$BUSCTL_BIN" --address="$USER_SERVICE_ENV" --user call \
        org.freedesktop.systemd1 \
        /org/freedesktop/systemd1 \
        org.freedesktop.systemd1.Manager \
        ResetFailedUnit s "$unit" >/dev/null 2>&1 || :
    user_systemctl start "$unit" || return 1
    # StartUnit only queues the job, so a Type=notify unit such as pulseaudio is
    # still activating when it returns. Rolling back then kills it mid-start.
    while :; do
        state=$(user_unit_state "$unit" 2>/dev/null) || state=
        case "$state" in
            active) return 0 ;;
            failed) return 1 ;;
        esac
        [ "$remaining" -gt 0 ] || return 1
        sleep 1
        remaining=$((remaining - 1))
    done
}

user_stop()
{
    local unit=$1
    user_terminal "$unit" 1
}

audio_modules_load()
{
    local parked=0

    audio_parked && parked=1
    rm -f "$ADSP_PARKED_MARKER"
    audio_module_load_safe || return 1
    if ! android_start "$BOLIDE_RMT_STORAGE_SERVICE"; then
        log_event err audio rmt-storage-start-failed
        return 1
    fi
    "$MODPROBE_BIN" -a $AUDIO_MODULES || return 1
    # The booted ADSP is already serving the card; a second boot=1 would take a
    # second modem PIL reference that one boot=0 cannot release.
    [ "$parked" -eq 1 ] && return 0
    if [ ! -w "$ADSP_BOOT_CONTROL" ]; then
        log_event err audio adsp-control-missing /sys/kernel/boot_adsp/boot
        return 1
    fi
    printf '1\n' > "$ADSP_BOOT_CONTROL" || return 1
    # The write only queues the PIL boot; the modem is ONLINE about a second
    # later and the sound card registers after that.
    wait_subsystem_state modem ONLINE
}

collapse_evidence_ready()
{
    local subsystem=$1
    local files
    local file
    local value

    case "$subsystem" in
        wifi|bluetooth) files=$WCNSS_PIL_COLLAPSE_FILES ;;
        audio) files=$ADSP_PIL_COLLAPSE_FILES ;;
        modem) files=$MODEM_PIL_COLLAPSE_FILES ;;
        *)
            PIL_RELEASE_REASON=unsupported-collapse-evidence
            return 1
            ;;
    esac

    if [ -z "$files" ]; then
        PIL_RELEASE_REASON="$subsystem-collapse-evidence-unconfigured"
        return 1
    fi

    for file in $files; do
        case "$file" in
            "$PIL_COLLAPSE_ROOT"/*) ;;
            *)
                PIL_RELEASE_REASON="$subsystem-collapse-file-outside-sys"
                return 1
                ;;
        esac
        if [ ! -r "$file" ]; then
            PIL_RELEASE_REASON="$subsystem-collapse-file-missing"
            return 1
        fi
        value=$(cat "$file" 2>/dev/null) || {
            PIL_RELEASE_REASON="$subsystem-collapse-file-unreadable"
            return 1
        }
        case "$value" in
            0|disabled) ;;
            *)
                PIL_RELEASE_REASON="$subsystem-collapse-value-retained"
                return 1
                ;;
        esac
    done
}

pil_release_verified()
{
    local subsystem=$1
    local module
    local pil_name

    case "$subsystem" in
        wifi|bluetooth)
            if [ "$subsystem" = wifi ]; then
                if module_loaded wlan; then
                    PIL_RELEASE_REASON=wlan-module-retained
                    return 1
                fi
                if android_service_running "$BOLIDE_BT_HAL_SERVICE"; then
                    PIL_RELEASE_REASON=wifi-wcnss-held-by-bluetooth
                    return 0
                fi
            else
                if android_service_running "$BOLIDE_BT_HAL_SERVICE"; then
                    PIL_RELEASE_REASON=bluetooth-hal-retained
                    return 1
                fi
                if module_loaded wlan; then
                    PIL_RELEASE_REASON=bluetooth-wcnss-held-by-wifi
                    return 0
                fi
            fi
            if wcnss_parked; then
                PIL_RELEASE_REASON=wcnss-parked-online
                return 0
            fi
            [ "$WCNSS_PIL_RELEASE_CONTROL_OK" -eq 1 ] ||
                [ -r "$WCNSS_PIL_RELEASE_MARKER" ] || {
                PIL_RELEASE_REASON=wcnss-pil-release-unconfirmed
                return 1
            }
            if [ -r "$WCNSS_PIL_CONTROL" ]; then
                if [ "$("$WCNSS_PIL_READ_BIN" \
                    "$WCNSS_PIL_CONTROL" 2>/dev/null)" != 0 ]; then
                    PIL_RELEASE_REASON=wcnss-pil-reference-retained
                    return 1
                fi
            fi
            pil_name=wcnss
            ;;
        audio)
            if audio_parked; then
                PIL_RELEASE_REASON=adsp-parked-online
                return 0
            fi
            [ "$ADSP_PIL_RELEASE_CONTROL_OK" -eq 1 ] ||
                [ -r "$ADSP_PIL_RELEASE_MARKER" ] || {
                PIL_RELEASE_REASON=adsp-pil-release-unconfirmed
                return 1
            }
            if [ -r "$ADSP_PIL_RELEASE_MARKER" ] &&
                [ "$(cat "$ADSP_PIL_RELEASE_MARKER" \
                    2>/dev/null || true)" = never-started ]; then
                PIL_RELEASE_REASON=adsp-pil-never-started
                return 0
            fi
            pil_name=modem
            ;;
        modem)
            if audio_parked; then
                PIL_RELEASE_REASON=modem-parked-by-audio
                return 0
            fi
            if android_service_running "$BOLIDE_RMT_STORAGE_SERVICE"; then
                PIL_RELEASE_REASON=modem-holder-retained
                return 1
            fi
            pil_name=modem
            ;;
        *)
            PIL_RELEASE_REASON=unsupported-pil
            return 1
            ;;
    esac

    if ! wait_subsystem_state "$pil_name" OFFLINE; then
        PIL_RELEASE_REASON="$pil_name-state-not-offline"
        return 1
    fi
    collapse_evidence_ready "$subsystem" || return 1
    PIL_RELEASE_REASON="$pil_name-pil-offline-collapse-verified"
}

# Audio stop releases the ADSP PIL and leaves the modules resident. Unloading
# them is not safe on Beluga: audio_swr leaves its soundwire bus registered
# without a release() and rmmod of audio_stub hangs in driver_detach (D state),
# which wedges the stop. Writing boot=0 drops the modem PIL reference cleanly
# and rmt_storage flushes the EFS back before the modem goes OFFLINE.
#
# On Beluga that release is not clean in RPM terms: the Q6 AXI port halt times
# out and the stale MPSS master state keeps the SoC out of VDD-min until the
# next reboot (about 12 mA asleep instead of 4.5, measured docked), while an
# idle booted Q6 sleeps normally. With AUDIO_PARK_ADSP the stop therefore keeps
# the ADSP booted and rmt_storage serving it.
audio_modules_unload()
{
    local failed=0
    local module
    local modules_seen=0
    if [ "$AUDIO_PARK_ADSP" = 1 ] &&
        [ "$(subsystem_state modem 2>/dev/null || printf unavailable)" = ONLINE ]; then
        if : > "$ADSP_PARKED_MARKER"; then
            log_event info audio adsp-parked-online
            return 0
        fi
        log_event err audio adsp-park-marker-failed "$ADSP_PARKED_MARKER"
    fi
    for module in $AUDIO_MODULES; do
        if module_loaded "$module"; then
            modules_seen=1
            break
        fi
    done
    if [ -w "$ADSP_BOOT_CONTROL" ]; then
        if printf '0\n' > "$ADSP_BOOT_CONTROL"; then
            if : > "$ADSP_PIL_RELEASE_MARKER"; then
                ADSP_PIL_RELEASE_CONTROL_OK=1
            else
                log_event err audio adsp-pil-release-marker-failed \
                    "$ADSP_PIL_RELEASE_MARKER"
                failed=1
            fi
        else
            log_event err audio adsp-pil-release-failed \
                "$ADSP_BOOT_CONTROL"
            failed=1
        fi
    elif [ -r "$ADSP_PIL_RELEASE_MARKER" ]; then
        :
    elif [ "$modules_seen" -eq 0 ]; then
        if ! printf 'never-started\n' > "$ADSP_PIL_RELEASE_MARKER"; then
            log_event err audio adsp-never-started-marker-failed \
                "$ADSP_PIL_RELEASE_MARKER"
            failed=1
        else
            ADSP_PIL_RELEASE_CONTROL_OK=1
        fi
    else
        log_event err audio adsp-control-missing "$ADSP_BOOT_CONTROL"
        failed=1
    fi
    return "$failed"
}

hardware_start()
{
    local subsystem=$1
    local state_name
    if ! valid_subsystem "$subsystem"; then
        log_event err "$subsystem" unsupported-subsystem
        return 2
    fi
    state_name="hardware-$subsystem"
    write_state "$state_name" starting requested

    local active_reason
    case "$subsystem" in
        wifi)
            rm -f "$WCNSS_PIL_RELEASE_MARKER" "$WCNSS_PARKED_MARKER"
            if [ ! -r "$WCNSS_CONTROL" ]; then
                fail_state "$state_name" wcnss-wlan-control-missing
                return 1
            fi
            if ! : < "$WCNSS_CONTROL"; then
                fail_state "$state_name" wcnss-device-open-failed
                return 1
            fi
            if [ ! -w "$WCNSS_PIL_CONTROL" ]; then
                fail_state "$state_name" wcnss-pil-control-missing
                return 1
            fi
            if ! wcnss_pil_hold; then
                fail_state "$state_name" wcnss-pil-start-failed
                return 1
            fi
            if ! "$MODPROBE_BIN" wlan; then
                fail_state "$state_name" wlan-module-load-failed
                return 1
            fi
            if ! wait_subsystem_state wcnss ONLINE; then
                fail_state "$state_name" wcnss-pil-start-timeout
                return 1
            fi
            active_reason=wcnss-online-wlan-module-loaded
            ;;
        bluetooth)
            rm -f "$WCNSS_PIL_RELEASE_MARKER" "$WCNSS_PARKED_MARKER"
            # The kernel publishes the PIL control only after /dev/wcnss_wlan
            # has been opened once, and that open boots the core. Without a
            # prior Wi-Fi start the control is missing, so open it as Wi-Fi
            # does. Record the boot time first so the NV download is waited out.
            if [ ! -e "$WCNSS_PIL_CONTROL" ]; then
                if [ ! -r "$WCNSS_CONTROL" ]; then
                    fail_state "$state_name" wcnss-wlan-control-missing
                    return 1
                fi
                uptime_seconds > "$WCNSS_HOLD_UPTIME_FILE" 2>/dev/null ||
                    rm -f "$WCNSS_HOLD_UPTIME_FILE"
                if ! : < "$WCNSS_CONTROL"; then
                    rm -f "$WCNSS_HOLD_UPTIME_FILE"
                    fail_state "$state_name" wcnss-device-open-failed
                    return 1
                fi
            fi
            if [ ! -w "$WCNSS_PIL_CONTROL" ]; then
                fail_state "$state_name" wcnss-pil-control-missing
                return 1
            fi
            if ! wcnss_pil_hold; then
                fail_state "$state_name" wcnss-pil-start-failed
                return 1
            fi
            if ! wait_subsystem_state wcnss ONLINE; then
                bluetooth_start_rollback
                fail_state "$state_name" wcnss-pil-start-timeout
                return 1
            fi
            wcnss_wait_nv_download
            if ! android_start_once "$BOLIDE_BT_CONFIG_SERVICE"; then
                bluetooth_start_rollback
                fail_state "$state_name" bt-address-config-failed
                return 1
            fi
            if ! android_start_once "$BOLIDE_BT_SETUP_SERVICE"; then
                bluetooth_start_rollback
                fail_state "$state_name" bt-vendor-setup-failed
                return 1
            fi
            # Bluetooth works without a fixed address, only pairings suffer.
            BOLIDE_GETPROP_BIN=$(find_property_tool getprop) \
                BOLIDE_SETPROP_BIN=$(find_property_tool setprop) \
                "$BT_ADDRESS_BIN" ||
                log_event warning bluetooth address-not-fixed
            if ! android_start "$BOLIDE_BT_HAL_SERVICE"; then
                bluetooth_start_rollback
                fail_state "$state_name" bt-hal-start-failed
                return 1
            fi
            active_reason=android-hal-running
            ;;
        audio)
            rm -f "$ADSP_PIL_RELEASE_MARKER"
            if ! audio_modules_load; then
                audio_modules_unload || true
                audio_rmt_storage_release || true
                fail_state "$state_name" audio-hardware-start-failed
                return 1
            fi
            active_reason=adsp-and-modules-ready
            ;;
        modem)
            if ! android_start "$BOLIDE_RMT_STORAGE_SERVICE"; then
                fail_state "$state_name" modem-holder-start-failed
                return 1
            fi
            active_reason=android-rmt-storage-running
            ;;
        gnss)
            # Android's ueventd rule for this node: owner gps, group system.
            # Without it the HAL runs but cannot reach the receiver.
            if [ -e "$GNSS_DEVICE" ] &&
                ! { chown 1021:1000 "$GNSS_DEVICE" &&
                    chmod 0664 "$GNSS_DEVICE"; }; then
                fail_state "$state_name" gnss-device-permissions-failed
                return 1
            fi
            if ! android_start "$BOLIDE_GNSS_HAL_SERVICE"; then
                fail_state "$state_name" gnss-hal-start-failed
                return 1
            fi
            active_reason=android-hal-running
            ;;
        sensors)
            if ! android_start "$BOLIDE_SENSOR_DAEMON_SERVICE"; then
                fail_state "$state_name" sensor-daemon-start-failed
                return 1
            fi
            if ! prepare_sensor_device_permissions; then
                android_stop "$BOLIDE_SENSOR_DAEMON_SERVICE" || true
                fail_state "$state_name" sensor-device-permissions-failed
                return 1
            fi
            if ! android_start "$BOLIDE_SENSOR_HAL_SERVICE"; then
                android_stop "$BOLIDE_SENSOR_DAEMON_SERVICE" || true
                fail_state "$state_name" sensor-hal-start-failed
                return 1
            fi
            active_reason=android-sensor-stack-running
            ;;
        touch)
            if ! touch_easy_wake_set 1; then
                fail_state "$state_name" "$TOUCH_FAULT_REASON"
                return 1
            fi
            active_reason=easy-wake-enabled
            ;;
        *)
            fail_state "$state_name" "unsupported-subsystem"
            return 2
            ;;
    esac
    if ! hardware_live "$subsystem"; then
        fail_state "$state_name" start-complete-but-liveness-failed
        return 1
    fi
    write_state "$state_name" active "$active_reason"
}

hardware_stop()
{
    local subsystem=$1
    local state_name
    local result=0
    local stopped_state=inactive
    local stopped_reason=stopped
    local wlan_seen=0
    if ! valid_subsystem "$subsystem"; then
        log_event err "$subsystem" unsupported-subsystem
        return 2
    fi
    state_name="hardware-$subsystem"
    write_state "$state_name" stopping requested

    case "$subsystem" in
        wifi)
            if [ -d "$SYS_MODULE_ROOT/wlan" ]; then
                wlan_seen=1
                "$RMMOD_BIN" wlan || result=1
            fi
            if module_loaded wlan; then
                result=1
            elif ! android_service_running "$BOLIDE_BT_HAL_SERVICE"; then
                wcnss_pil_release wifi "$wlan_seen" || result=1
            fi
            ;;
        bluetooth)
            android_stop "$BOLIDE_BT_HAL_SERVICE" || result=1
            if ! module_loaded wlan; then
                wcnss_pil_release bluetooth 1 || result=1
            fi
            ;;
        audio)
            audio_modules_unload || result=1
            ;;
        modem)
            if audio_pil_held; then
                log_event warn modem rmt-storage-held-by-audio
            else
                android_stop "$BOLIDE_RMT_STORAGE_SERVICE" || result=1
            fi
            ;;
        gnss)
            # The HAL puts the receiver to sleep ten seconds after the last
            # session. Stopping it earlier leaves the receiver drawing 6 mA.
            # Idle, the HAL never wakes the CPU, so it stays.
            ;;
        sensors)
            android_stop "$BOLIDE_SENSOR_HAL_SERVICE" || result=1
            android_stop "$BOLIDE_SENSOR_DAEMON_SERVICE" || result=1
            if [ "$result" -ne 0 ] || ! sensor_stack_stopped allow-unstarted; then
                fail_state "$state_name" sensor-stack-stop-unverified
                return 1
            fi
            ;;
        touch)
            if ! touch_easy_wake_set 0; then
                fail_state "$state_name" "$TOUCH_FAULT_REASON"
                return 1
            fi
            ;;
        *)
            fail_state "$state_name" "unsupported-subsystem"
            return 2
            ;;
    esac

    if [ "$subsystem" = wifi ] || [ "$subsystem" = bluetooth ] ||
        [ "$subsystem" = audio ] || [ "$subsystem" = modem ]; then
        if pil_release_verified "$subsystem"; then
            stopped_state=inactive
            stopped_reason=$PIL_RELEASE_REASON
        else
            case "$PIL_RELEASE_REASON" in
                wifi-collapse-*|bluetooth-collapse-*|audio-collapse-*|modem-collapse-*)
                    stopped_state=degraded
                    stopped_reason=$PIL_RELEASE_REASON
                    ;;
                *)
                    fail_state "$state_name" "$PIL_RELEASE_REASON"
                    return 1
                    ;;
            esac
        fi
    fi

    if [ "$subsystem" = audio ] && ! audio_rmt_storage_release; then
        fail_state "$state_name" audio-rmt-storage-retained
        return 1
    fi

    write_state "$state_name" "$stopped_state" "$stopped_reason"
    [ "$result" -eq 0 ]
}

start_wifi()
{
    system_start_chain connman.service wpa_supplicant.service
}

stop_wifi()
{
    local result=0
    system_stop connman.service || result=1
    system_stop wpa_supplicant.service || result=1
    return "$result"
}

start_bluetooth()
{
    system_start_chain bluetooth.service bluebinder.service
}

stop_bluetooth()
{
    local result=0
    system_stop bluetooth.service || result=1
    system_stop bluebinder.service || result=1
    return "$result"
}

start_audio()
{
    user_start profiled.service || return 1
    user_start pulseaudio.service || {
        user_stop pulseaudio.socket
        return 1
    }

    if "$SYSTEMCTL_BIN" is-active --quiet bluetooth.service; then
        user_start mpris-proxy.service ||
            log_event warning audio mpris-proxy-unavailable optional
    fi
}

stop_audio()
{
    local result=0
    # ngfd (bolide-ngfd.service) and profiled are not part of the audio bundle:
    # haptic feedback needs neither the ADSP nor PulseAudio.
    user_stop mpris-proxy.service || result=1
    user_stop pulseaudio.service || result=1
    user_stop pulseaudio.socket || result=1
    return "$result"
}

start_gnss()
{
    # bolide-powerd runs the client itself while it wants positions.
    if [ -x "$GNSS_CLIENT" ] && [ -e "$GNSS_DEVICE" ]; then
        write_state gnss active gnss-hal-ready
    else
        write_state gnss degraded gnss-provider-not-installed
    fi
}

start_sensors()
{
    system_start sensorfwd.service
}

stop_sensors()
{
    system_stop sensorfwd.service
}

ensure_hardware()
{
    local subsystem=$1
    local unit="bolide-hardware@$subsystem.service"

    if "$SYSTEMCTL_BIN" is-active --quiet "$unit"; then
        if hardware_live "$subsystem"; then
            if [ "$subsystem" = touch ]; then
                write_state "hardware-touch" active easy-wake-enabled
            else
                write_state "hardware-$subsystem" active validated-existing
            fi
            return 0
        fi
        write_state "hardware-$subsystem" faulted stale-remain-after-exit
        log_event warning "hardware-$subsystem" stale-unit-restart
        "$SYSTEMCTL_BIN" restart "$unit" || return 1
    else
        "$SYSTEMCTL_BIN" reset-failed "$unit" >/dev/null 2>&1 || true
        "$SYSTEMCTL_BIN" start "$unit" || return 1
    fi

    if ! hardware_live "$subsystem"; then
        fail_state "hardware-$subsystem" start-liveness-failed
        return 1
    fi
    if [ "$subsystem" = touch ]; then
        write_state "hardware-touch" active easy-wake-enabled
    else
        write_state "hardware-$subsystem" active restarted-or-started-validated
    fi
}

start_subsystem()
{
    local subsystem=$1
    if ! valid_subsystem "$subsystem"; then
        log_event err "$subsystem" unsupported-subsystem
        return 2
    fi
    write_state "$subsystem" starting requested

    if ! ensure_hardware "$subsystem"; then
        fail_state "$subsystem" hardware-start-failed
        return 1
    fi

    case "$subsystem" in
        wifi)
            if start_wifi; then
                write_state wifi active connman-wpa-ready
            else
                stop_wifi || true
                fail_state wifi consumer-start-failed
            fi
            ;;
        bluetooth)
            if start_bluetooth; then
                write_state bluetooth active bluebinder-bluez-ready
            else
                stop_bluetooth || true
                fail_state bluetooth consumer-start-failed
            fi
            ;;
        audio)
            if start_audio; then
                write_state audio active user-audio-stack-ready
            else
                stop_audio || true
                fail_state audio consumer-start-failed
            fi
            ;;
        modem)
            write_state modem active rmt-storage-ready
            ;;
        gnss)
            start_gnss || fail_state gnss consumer-start-failed
            ;;
        sensors)
            if start_sensors; then
                write_state sensors active sensorfw-ready
            else
                stop_sensors || true
                fail_state sensors consumer-start-failed
            fi
            ;;
        touch)
            write_state touch active easy-wake-ready
            ;;
        *)
            fail_state "$subsystem" unsupported-subsystem
            return 2
            ;;
    esac
}

# Stopping the last consumer makes systemd stop the StopWhenUnneeded hardware
# unit on its own, which runs hardware-stop concurrently. A second teardown
# raced it (rmmod saw the module already going away), so wait for the unit
# instead whenever it is not settled inactive.
hardware_unit_in_flight()
{
    case "$("$SYSTEMCTL_BIN" show -p ActiveState --value \
        "bolide-hardware@$1.service" 2>/dev/null)" in
        active|activating|deactivating|reloading) return 0 ;;
    esac
    return 1
}

stop_subsystem()
{
    local subsystem=$1
    local result=0
    local hardware_reason
    if ! valid_subsystem "$subsystem"; then
        log_event err "$subsystem" unsupported-subsystem
        return 2
    fi
    write_state "$subsystem" stopping requested

    case "$subsystem" in
        wifi) stop_wifi || result=1 ;;
        bluetooth) stop_bluetooth || result=1 ;;
        audio) stop_audio || result=1 ;;
        modem) ;;
        gnss) ;;
        sensors) stop_sensors || result=1 ;;
        touch) ;;
        *)
            fail_state "$subsystem" unsupported-subsystem
            return 2
            ;;
    esac

    if [ "$result" -ne 0 ]; then
        fail_state "$subsystem" consumers-stop-failed
        return 1
    fi
    if ! rm -f \
        "$STATE_DIR/hardware-$subsystem.state" \
        "$STATE_DIR/hardware-$subsystem.reason"; then
        fail_state "$subsystem" hardware-stop-state-reset-failed
        return 1
    fi
    if [ "${2:-}" = unit ] &&
        "$SYSTEMCTL_BIN" is-active --quiet \
            "bolide-hardware@$subsystem.service"; then
        # Reverse systemd ordering defers hardware ExecStop until this
        # unit exits. The status probe verifies teardown afterward.
        write_state "$subsystem" stopping 'consumers-stopped;hardware-stop-pending'
        return 0
    fi
    if hardware_unit_in_flight "$subsystem"; then
        if ! system_stop "bolide-hardware@$subsystem.service"; then
            fail_state "$subsystem" hardware-stop-failed
            return 1
        fi
        # A teardown that finished before the stale state was cleared left no
        # record. Repeating it is idempotent.
        if [ ! -r "$STATE_DIR/hardware-$subsystem.state" ] &&
            ! hardware_stop "$subsystem"; then
            fail_state "$subsystem" hardware-stop-failed
            return 1
        fi
    elif ! hardware_stop "$subsystem"; then
        fail_state "$subsystem" hardware-stop-failed
        return 1
    fi
    if [ -r "$STATE_DIR/hardware-$subsystem.state" ]; then
        case "$(cat "$STATE_DIR/hardware-$subsystem.state")" in
            inactive)
                write_state "$subsystem" inactive \
                    consumers-stopped-hardware-stopped
                ;;
            degraded)
                hardware_reason=$(cat \
                    "$STATE_DIR/hardware-$subsystem.reason" \
                    2>/dev/null || printf unknown)
                case "$subsystem:$hardware_reason" in
                    wifi:wifi-collapse-*|bluetooth:bluetooth-collapse-*|audio:audio-collapse-*|modem:modem-collapse-*)
                        write_state "$subsystem" degraded \
                            "consumers-stopped;hardware-degraded:$hardware_reason"
                        ;;
                    *)
                        fail_state "$subsystem" \
                            "hardware-faulted:$hardware_reason"
                        return 1
                        ;;
                esac
                ;;
            *)
                fail_state "$subsystem" \
                    "hardware-faulted:$(cat "$STATE_DIR/hardware-$subsystem.reason" 2>/dev/null || printf unknown)"
                return 1
                ;;
        esac
    else
        fail_state "$subsystem" hardware-stop-state-missing
        return 1
    fi
}

print_status()
{
    local subsystem=$1
    local value
    local reason
    if ! valid_subsystem "$subsystem"; then
        printf '%s unknown unsupported-subsystem\n' "$subsystem"
        return 2
    fi
    if [ ! -f "$STATE_DIR/$subsystem.state" ]; then
        printf '%s unknown not-requested\n' "$subsystem"
        return 0
    fi
    value=$(cat "$STATE_DIR/$subsystem.state")
    reason=$(cat "$STATE_DIR/$subsystem.reason" 2>/dev/null || printf unknown)
    printf '%s %s %s\n' "$subsystem" "$value" "$reason"
}

print_hardware_status()
{
    local subsystem=$1
    local state_name
    local value
    local reason
    local sleep_status
    local gesture
    if ! valid_subsystem "$subsystem"; then
        printf 'hardware-%s unknown unsupported-subsystem\n' "$subsystem"
        return 2
    fi
    state_name="hardware-$subsystem"
    if [ ! -f "$STATE_DIR/$state_name.state" ]; then
        printf '%s unknown not-requested\n' "$state_name"
    else
        value=$(cat "$STATE_DIR/$state_name.state")
        reason=$(cat "$STATE_DIR/$state_name.reason" 2>/dev/null || printf unknown)
        printf '%s %s %s\n' "$state_name" "$value" "$reason"
    fi
    if [ "$subsystem" = touch ]; then
        sleep_status=unknown
        gesture=unknown
        if resolve_touch_easy_wake_file; then
            sleep_status=$("$TOUCH_READ_BIN" \
                "$TOUCH_SLEEP_STATUS" 2>/dev/null || printf unknown)
            gesture=$("$TOUCH_READ_BIN" \
                "$TOUCH_EASY_WAKE_GESTURE" 2>/dev/null || printf unknown)
        fi
        printf 'touch-diagnostics sleep_status=%s gesture=%s\n' \
            "$sleep_status" "$gesture"
    fi
}

finish_unit_stop()
{
    local subsystem=$1
    local hardware_state=$2
    local unit state consumers recorded reason
    case "$hardware_state" in
        active|activating|deactivating|reloading) return 0 ;;
    esac
    case "$subsystem" in
        wifi) consumers='connman.service wpa_supplicant.service' ;;
        bluetooth) consumers='bluetooth.service bluebinder.service' ;;
        sensors) consumers=sensorfwd.service ;;
        *) consumers= ;;
    esac
    for unit in "bolide-subsystem@$subsystem.service" $consumers; do
        state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$unit" 2>/dev/null) ||
            state=unknown
        case "$state" in
            active|activating|deactivating|reloading) return 0 ;;
            inactive|failed) ;;
            *) fail_state "$subsystem" unit-stop-unverified; return 1 ;;
        esac
    done
    if [ "$hardware_state" = failed ]; then
        fail_state "hardware-$subsystem" hardware-stop-unit-failed
        fail_state "$subsystem" hardware-stop-failed
        return 1
    fi
    if [ "$subsystem" = sensors ]; then
        if [ "$hardware_state" != inactive ] ||
            [ "$(cat "$STATE_DIR/hardware-sensors.state" 2>/dev/null)" != inactive ] ||
            [ "$(cat "$STATE_DIR/hardware-sensors.reason" 2>/dev/null)" != stopped ] ||
            ! sensor_stack_stopped; then
            fail_state hardware-sensors sensor-stack-stop-unverified
            fail_state sensors hardware-stop-failed
            return 1
        fi
        write_state sensors inactive consumers-stopped-hardware-stopped
        return 0
    fi
    if [ "$hardware_state" != inactive ]; then
        fail_state "$subsystem" "hardware-stop-unverified:$hardware_state"
        return 1
    fi
    if [ ! -r "$STATE_DIR/hardware-$subsystem.state" ]; then
        fail_state "$subsystem" hardware-stop-state-missing
        return 1
    fi
    recorded=$(cat "$STATE_DIR/hardware-$subsystem.state")
    reason=$(cat "$STATE_DIR/hardware-$subsystem.reason" 2>/dev/null ||
        printf unknown)
    if hardware_live "$subsystem" &&
        [ "$subsystem" != gnss ] &&
        ! { [ "$subsystem" = modem ] && audio_parked; }; then
        fail_state "$subsystem" "hardware-faulted:live-after-stop"
        return 1
    fi
    case "$recorded:$subsystem:$reason" in
        inactive:*)
            write_state "$subsystem" inactive \
                consumers-stopped-hardware-stopped
            ;;
        degraded:wifi:wifi-collapse-*|degraded:bluetooth:bluetooth-collapse-*|degraded:audio:audio-collapse-*|degraded:modem:modem-collapse-*)
            write_state "$subsystem" degraded \
                "consumers-stopped;hardware-degraded:$reason"
            ;;
        *)
            fail_state "$subsystem" "hardware-faulted:$reason"
            return 1
            ;;
    esac
}

hardware_status()
{
    local subsystem=$1
    local state_name
    local value
    local reason
    local sleep_status
    local gesture
    if ! valid_subsystem "$subsystem"; then
        printf 'hardware-%s unknown unsupported-subsystem\n' "$subsystem"
        return 2
    fi
    state_name="hardware-$subsystem"
    if [ ! -f "$STATE_DIR/$state_name.state" ]; then
        printf '%s unknown not-requested\n' "$state_name"
    else
        value=$(cat "$STATE_DIR/$state_name.state")
        reason=$(cat "$STATE_DIR/$state_name.reason" 2>/dev/null || printf unknown)
        printf '%s %s %s\n' "$state_name" "$value" "$reason"
    fi
    if [ "$subsystem" = touch ]; then
        sleep_status=unknown
        gesture=unknown
        if resolve_touch_easy_wake_file; then
            sleep_status=$("$TOUCH_READ_BIN" \
                "$TOUCH_SLEEP_STATUS" 2>/dev/null || printf unknown)
            gesture=$("$TOUCH_READ_BIN" \
                "$TOUCH_EASY_WAKE_GESTURE" 2>/dev/null || printf unknown)
        fi
        printf 'touch-diagnostics sleep_status=%s gesture=%s\n' \
            "$sleep_status" "$gesture"
    fi
}

finish_sensor_unit_stop()
{
    local hardware_state=$1
    local unit state
    case "$hardware_state" in
        active|activating|deactivating|reloading) return 0 ;;
    esac
    for unit in bolide-subsystem@sensors.service sensorfwd.service; do
        state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$unit" 2>/dev/null) ||
            state=unknown
        case "$state" in
            active|activating|deactivating|reloading) return 0 ;;
            inactive|failed) ;;
            *) fail_state sensors sensor-unit-stop-unverified; return 1 ;;
        esac
    done
    if [ "$hardware_state" != inactive ] ||
        [ "$(cat "$STATE_DIR/hardware-sensors.state" 2>/dev/null)" != inactive ] ||
        [ "$(cat "$STATE_DIR/hardware-sensors.reason" 2>/dev/null)" != stopped ] ||
        ! sensor_stack_stopped; then
        fail_state hardware-sensors sensor-stack-stop-unverified
        fail_state sensors hardware-stop-failed
        return 1
    fi
    write_state sensors inactive consumers-stopped-hardware-stopped
}

hardware_status()
{
    local subsystem=$1
    local unit
    local state
    local recorded
    local audio_pil_state
    if ! valid_subsystem "$subsystem"; then
        return 2
    fi
    unit="bolide-hardware@$subsystem.service"
    state=$("$SYSTEMCTL_BIN" show -p ActiveState --value "$unit" 2>/dev/null || printf unknown)
    if [ "$(cat "$STATE_DIR/$subsystem.state" 2>/dev/null)" = stopping ] &&
        [ "$(cat "$STATE_DIR/$subsystem.reason" 2>/dev/null)" = 'consumers-stopped;hardware-stop-pending' ]; then
        finish_unit_stop "$subsystem" "$state"
        return $?
    fi
    case "$state" in
        activating|deactivating|reloading)
            write_state "hardware-$subsystem" transitioning "systemd-unit-$state"
            return 0
            ;;
    esac
    if hardware_live "$subsystem"; then
        if [ "$state" = active ]; then
            if [ "$subsystem" = touch ]; then
                write_state "hardware-touch" active easy-wake-enabled
            else
                write_state "hardware-$subsystem" active liveness-verified
            fi
        else
            if [ "$subsystem" = touch ] &&
                [ -r "$STATE_DIR/hardware-touch.reason" ]; then
                case "$(cat "$STATE_DIR/hardware-touch.reason" \
                    2>/dev/null || printf unknown)" in
                    touch-*) return 1 ;;
                    easy-wake-enabled)
                        if [ "$(cat "$STATE_DIR/touch.state" \
                            2>/dev/null || printf unknown)" = active ] &&
                            [ "$(cat "$STATE_DIR/touch.reason" \
                                2>/dev/null || printf unknown)" \
                                = easy-wake-ready ]; then
                            write_state hardware-touch active easy-wake-enabled
                            return 0
                        fi
                        ;;
                esac
            fi
            if [ "$subsystem" = modem ] && audio_parked; then
                write_state hardware-modem inactive modem-parked-by-audio
                return 0
            fi
            # A stopped receiver keeps its HAL running, see hardware_stop.
            if [ "$subsystem" = gnss ] && [ "$state" = inactive ]; then
                write_state hardware-gnss inactive stopped
                return 0
            fi
            write_state "hardware-$subsystem" faulted "live-without-active-unit:$state"
            return 1
        fi
        return 0
    fi
    if [ "$subsystem" = audio ] && ! audio_parked && audio_pil_held; then
        write_state hardware-audio faulted \
            "adsp-held-without-active-unit:$state"
        return 1
    fi
    if [ "$subsystem" = audio ] &&
        [ "$(subsystem_state modem 2>/dev/null || printf unavailable)" = OFFLINE ] &&
        [ -r "$STATE_DIR/hardware-audio.state" ] &&
        [ "$(cat "$STATE_DIR/hardware-audio.state")" = degraded ] &&
        case "$(cat "$STATE_DIR/hardware-audio.reason" 2>/dev/null)" in
            audio-collapse-*) true ;;
            *) false ;;
        esac; then
        if [ "$state" = failed ] &&
            ! "$SYSTEMCTL_BIN" reset-failed "$unit"; then
            write_state hardware-audio faulted reset-failed-error
            return 1
        fi
        return 0
    fi
    if [ "$subsystem" = audio ]; then
        audio_pil_state=$(subsystem_state modem \
            2>/dev/null || printf unavailable)
        if [ "$audio_pil_state" != OFFLINE ] &&
            [ -r "$STATE_DIR/hardware-audio.state" ] &&
            [ "$(cat "$STATE_DIR/hardware-audio.state")" = degraded ] &&
            case "$(cat "$STATE_DIR/hardware-audio.reason" 2>/dev/null)" in
                audio-collapse-*) true ;;
                *) false ;;
            esac; then
            write_state hardware-audio faulted \
                "audio-modem-state-not-offline:$audio_pil_state"
            return 1
        fi
    fi
    if [ "$subsystem" = wifi ] && ! wcnss_parked &&
        [ "$(subsystem_state wcnss 2>/dev/null ||
            printf unavailable)" != OFFLINE ] &&
        ! android_service_running "$BOLIDE_BT_HAL_SERVICE"; then
        write_state hardware-wifi faulted \
            "wcnss-state-not-offline:$(subsystem_state wcnss \
                2>/dev/null || printf unavailable)"
        return 1
    fi
    if [ "$subsystem" = bluetooth ] && ! wcnss_parked &&
        [ "$(subsystem_state wcnss 2>/dev/null ||
            printf unavailable)" != OFFLINE ] &&
        ! module_loaded wlan; then
        write_state hardware-bluetooth faulted \
            "wcnss-state-not-offline:$(subsystem_state wcnss \
                2>/dev/null || printf unavailable)"
        return 1
    fi
    if [ "$subsystem" = modem ]; then
        if [ "$(subsystem_state modem 2>/dev/null ||
                printf unavailable)" != OFFLINE ]; then
            write_state hardware-modem faulted \
                "modem-state-not-offline:$(subsystem_state modem \
                    2>/dev/null || printf unavailable)"
            return 1
        fi
    fi
    if [ "$subsystem" = touch ]; then
        case "$state" in
            inactive|failed)
                if touch_easy_wake_stopped; then
                    if [ "$state" = failed ] &&
                        ! "$SYSTEMCTL_BIN" reset-failed "$unit"; then
                        write_state hardware-touch faulted \
                            reset-failed-error
                        return 1
                    fi
                    write_state hardware-touch inactive stopped
                    write_state touch inactive \
                        consumers-stopped-hardware-stopped
                    return 0
                fi
                ;;
        esac
    fi
    recorded=not-requested
    if [ -r "$STATE_DIR/hardware-$subsystem.state" ]; then
        recorded=$(cat "$STATE_DIR/hardware-$subsystem.state")
    fi
    if [ "$state" = inactive ] &&
        [ "$recorded" != active ] &&
        [ "$recorded" != starting ]; then
        return 0
    fi
    write_state "hardware-$subsystem" faulted "liveness-failed-unit:$state"
    return 1
}

require_hardware()
{
    local subsystem=$1
    local state_file
    if ! valid_subsystem "$subsystem"; then
        return 2
    fi
    state_file="$STATE_DIR/hardware-$subsystem.state"
    if [ ! -r "$state_file" ] ||
        [ "$(cat "$state_file")" != active ] ||
        ! hardware_live "$subsystem"; then
        log_event err "$subsystem" hardware-not-active "required by user service"
        return 1
    fi
}

case "${1:-}" in
    hardware-start)
        [ "$#" -eq 2 ] || exit 2
        hardware_start "$2"
        ;;
    hardware-stop)
        [ "$#" -eq 2 ] || exit 2
        hardware_stop "$2"
        ;;
    hardware-status)
        [ "$#" -eq 2 ] || exit 2
        hardware_status "$2"
        ;;
    start)
        [ "$#" -eq 2 ] || exit 2
        start_subsystem "$2"
        ;;
    stop)
        [ "$#" -eq 2 ] || exit 2
        stop_subsystem "$2"
        ;;
    stop-unit)
        [ "$#" -eq 2 ] || exit 2
        stop_subsystem "$2" unit
        ;;
    status)
        if [ "$#" -eq 2 ]; then
            hardware_status "$2" || true
            print_status "$2"
            print_hardware_status "$2"
        else
            for subsystem in wifi bluetooth audio modem gnss sensors touch; do
                hardware_status "$subsystem" || true
                print_status "$subsystem"
                print_hardware_status "$subsystem"
            done
        fi
        ;;
    require-hardware)
        [ "$#" -eq 2 ] || exit 2
        require_hardware "$2"
        ;;
    *)
        printf 'usage: %s {start|stop|status} {wifi|bluetooth|audio|modem|gnss|sensors|touch}\n' "$0" >&2
        exit 2
        ;;
esac
