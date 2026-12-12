#!/bin/sh

set -eu

source_dir=${1:-}
touch_patch=${2:-}
fuel_gauge_cycle_patch=${3:-}
fuel_gauge_ima_patch=${4:-}
usb_ffs_autopm_patch=${5:-}

if [ -z "$source_dir" ] || [ ! -d "$source_dir" ]; then
    echo "Usage: $0 KERNEL_SOURCE_DIR [TOUCH_PATCH]" >&2
    exit 2
fi

require_text()
{
    file=$1
    text=$2
    grep -Fq "$text" "$source_dir/$file" || {
        echo "Missing candidate source invariant in $file: $text" >&2
        exit 1
    }
}

check_gpu_power_levels()
{
    awk '
        /qcom,gpu-pwrlevel@[0-9]+[[:space:]]*\{/ {
            active = 1
            level_index = frequency = bus = bus_min = bus_max = -1
        }
        active && /reg = </ {
            level_index = $3; gsub(/[^0-9]/, "", level_index)
            level_index += 0
        }
        active && /qcom,gpu-freq = </ {
            frequency = $3; gsub(/[^0-9]/, "", frequency)
            frequency += 0
        }
        active && /qcom,bus-freq = </ { bus = $3; gsub(/[^0-9]/, "", bus) }
        active && /qcom,bus-min = </ { bus_min = $3; gsub(/[^0-9]/, "", bus_min) }
        active && /qcom,bus-max = </ { bus_max = $3; gsub(/[^0-9]/, "", bus_max) }
        active && /^[[:space:]]*};/ {
            if (level_index != count || frequency <= 0 || bus < 0 ||
                bus_min < 0 || bus_max < bus_min ||
                (count > 0 && frequency >= previous))
                invalid = 1
            previous = frequency
            count++
            active = 0
        }
        END {
            exit invalid || active || count < 2 || previous != 19200000 ||
                bus != 0 || bus_min != 0 || bus_max != 0
        }
    ' "$1" || {
        echo "GPU levels must descend contiguously to a final no-bus maintenance state" >&2
        return 1
    }
}

check_gpu_power_levels \
    "$source_dir/arch/arm64/boot/dts/qcom/msm8909w-gpu.dtsi"

require_text \
    drivers/usb/phy/Kconfig \
    'config BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND'
require_text \
    drivers/usb/phy/phy-msm-usb.c \
    'IS_ENABLED(CONFIG_BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND)'
require_text \
    arch/arm/boot/dts/oppo/sdw3100-msm8909w-oppo-common.dtsi \
    'qcom,hsusb-otg-lpm-on-dev-suspend;'
require_text \
    drivers/soc/qcom/wcnss/Kconfig \
    'config BOLIDE_BELUGA_WCNSS_PIL_CONTROL'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'kobject_add(&control->kobj, kernel_kobj, "boot_wcnss")'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'subsystem_put(penv->pil)'
awk '
    /ret = wcnss_pil_get_locked\(pil_control,/ {
        acquired = 1
    }
    acquired && /pil_control->initialized = true/ {
        initialized = 1
    }
    acquired && initialized && /wcnss_pil_control_publish\(pil_control\);/ {
        published = 1
        exit
    }
    END {
        exit published ? 0 : 1
    }
' "$source_dir/drivers/soc/qcom/wcnss/wcnss_wlan.c" || {
    echo "WCNSS PIL control is published before trigger completion" >&2
    exit 1
}
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'struct wcnss_pil_control'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'platform_get_drvdata(pdev)'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'wcnss_pil_control_destroy(platform_get_drvdata(pdev))'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'cancel_delayed_work_sync(&penv->wcnss_pm_qos_del_req)'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'wcnss_pil_suspend_lock(WCNSS_PIL_PM_TRY)'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'control->ready = true'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'down_read_trylock(&wcnss_pm_sem)'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'WCNSS_PIL_PM_TRY'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'wait_for_completion(&wcnss_file_drained)'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'ret = rc;'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'wcnss_file_lifetime_get()'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'wcnss_stop_accepting_opens()'
require_text \
    drivers/soc/qcom/wcnss/wcnss_wlan.c \
    'complete_all(&penv->trigger_done)'
awk '
    /static int[[:space:]]*$/ {
        possible_trigger = 1
        next
    }
    possible_trigger && /wcnss_trigger_config\(struct platform_device/ {
        in_trigger = 1
        possible_trigger = 0
        next
    }
    in_trigger && /\/\* Driver requires to directly vote/ {
        in_trigger = 0
    }
    in_trigger && /penv = NULL;/ {
        found = 1
    }
    END {
        exit found ? 1 : 0
    }
' "$source_dir/drivers/soc/qcom/wcnss/wcnss_wlan.c" || {
    echo "WCNSS trigger failure invalidates penv before remove" >&2
    exit 1
}
awk '
    /wcnss_file_lifetime_put\(void\)/ {
        in_put = 1
    }
    in_put && /complete_all\(&wcnss_file_drained\)/ {
        drained = 1
        exit
    }
    END {
        exit drained ? 0 : 1
    }
' "$source_dir/drivers/soc/qcom/wcnss/wcnss_wlan.c" || {
    echo "WCNSS remove drain completion is not published by the last file" >&2
    exit 1
}
awk '
    /wcnss_wlan_remove\(struct platform_device \*pdev\)/ {
        in_remove = 1
    }
    in_remove && /wcnss_stop_accepting_opens\(\);/ {
        stopped = 1
    }
    in_remove && stopped && /wcnss_pil_control_destroy/ {
        ordered = 1
        exit
    }
    END {
        exit ordered ? 0 : 1
    }
' "$source_dir/drivers/soc/qcom/wcnss/wcnss_wlan.c" || {
    echo "WCNSS remove tears down before active opens drain" >&2
    exit 1
}
awk '
    /static void __exit wcnss_wlan_exit/ {
        in_exit = 1
    }
    in_exit && /platform_driver_unregister\(&wcnss_wlan_driver\)/ {
        drivers_done = 1
    }
    in_exit && /unregister_pm_notifier/ {
        if (drivers_done)
            notifier_after_drivers = 1
        else
            notifier_before_drivers = 1
    }
    END {
        exit notifier_after_drivers && !notifier_before_drivers ? 0 : 1
    }
' "$source_dir/drivers/soc/qcom/wcnss/wcnss_wlan.c" || {
    echo "WCNSS PM notifier is unregistered before driver teardown" >&2
    exit 1
}
if grep -Fq 'boot_wcnss_obj' \
    "$source_dir/drivers/soc/qcom/wcnss/wcnss_wlan.c"; then
    echo "WCNSS PIL control is still owned by global penv state" >&2
    exit 1
fi

if grep -Fq 'qcom,pil-force-shutdown' \
    "$source_dir/arch/arm/boot/dts/oppo/sdw3100-msm8909w-oppo-common.dtsi"; then
    echo "Beluga candidate source introduced a force PIL shutdown" >&2
    exit 1
fi

cyttsp5_core=drivers/input/touchscreen/cyttsp5/cyttsp5_core.c
cyttsp5_platform=drivers/input/touchscreen/cyttsp5/cyttsp5_platform.c

require_text \
    "$cyttsp5_core" \
    'static int cyttsp5_put_device_into_sleep_(struct cyttsp5_core_data *cd,'
require_text \
    "$cyttsp5_core" \
    '		bool easy_wakeup_enable)'
require_text \
    "$cyttsp5_core" \
    'flag |= !easy_wakeup_enable;'
require_text \
    "$cyttsp5_core" \
    'easy_wakeup_enable = !!cd->easy_wakeup_enable;'
require_text \
    "$cyttsp5_core" \
    'cyttsp5_put_device_into_sleep_(cd, easy_wakeup_enable);'
require_text \
    "$cyttsp5_core" \
    'rc = enable_irq_wake(cd->irq);'
require_text \
    "$cyttsp5_core" \
    'cd->irq_wake = true;'
require_text \
    "$cyttsp5_core" \
    'if (value > 1)'
require_text \
    "$cyttsp5_core" \
    'if (cd->sleep_state != SS_SLEEP_OFF)'
require_text \
    "$cyttsp5_core" \
    'ret = -EBUSY;'
require_text \
    "$cyttsp5_core" \
    'cd->easy_wakeup_enable = 0;'
require_text \
    "$cyttsp5_core" \
    'cd->irq_enabled = false;'
require_text \
    "$cyttsp5_core" \
    'if (rc && !irq_enabled)'
require_text \
    "$cyttsp5_core" \
    'if (fallback_rc)'
require_text \
    "$cyttsp5_core" \
    'static int cyttsp5_drain_irq_wake_(struct cyttsp5_core_data *cd)'
require_text \
    "$cyttsp5_core" \
    'rc = disable_irq_wake(cd->irq);'
require_text \
    "$cyttsp5_core" \
    'return rc ? rc : 1;'
require_text \
    "$cyttsp5_core" \
    '#define CY_SLEEP_OWNER_UNKNOWN (CY_SLEEP_EASYWAKEUP + 1)'
require_text \
    "$cyttsp5_platform" \
    'bool pinctrl_released = false;'
require_text \
    "$cyttsp5_platform" \
    'bool vddio_disabled = false;'
require_text \
    "$cyttsp5_platform" \
    'bool vdd_disabled = false;'
require_text \
    "$cyttsp5_platform" \
    'bool bus_pullup_disabled = false;'
require_text \
    "$cyttsp5_platform" \
    'rollback:'
require_text \
    "$cyttsp5_platform" \
    '"pmx_ts_active"'
require_text \
    "$cyttsp5_platform" \
    'bool vdd_enabled = false;'
require_text \
    "$cyttsp5_platform" \
    'bool vddio_enabled = false;'
require_text \
    "$cyttsp5_platform" \
    'bool bus_pullup_enabled = false;'
require_text \
    "$cyttsp5_platform" \
    'bool pinctrl_active = false;'
require_text \
    "$cyttsp5_platform" \
    'int cyttsp5_xres(struct cyttsp5_core_platform_data *pdata,'
require_text \
    "$cyttsp5_platform" \
    'rc = cyttsp5_xres(pdata,dev);'
require_text \
    "$cyttsp5_platform" \
    'bool rollback_failed = false;'
require_text \
    "$cyttsp5_platform" \
    'return rollback_failed ? -EOWNERDEAD : rc;'
require_text \
    "$cyttsp5_core" \
    'rc = -EOWNERDEAD;'
require_text \
    "$cyttsp5_core" \
    'if (rc == -EOWNERDEAD)'
require_text \
    "$cyttsp5_core" \
    '} else if (rc < 0) {'
require_text \
    "$cyttsp5_platform" \
    'cyttsp5_set_power_mode(dev, CY_SLEEP_EASYWAKEUP);'
require_text \
    "$cyttsp5_platform" \
    'cyttsp5_set_power_mode(dev, CY_SLEEP_PWD);'
require_text \
    "$cyttsp5_platform" \
    'static void cyttsp5_set_power_mode(struct device *dev, u8 mode)'
require_text \
    "$cyttsp5_platform" \
    'cyttsp5_set_power_mode(dev, CY_SLEEP_OWNER_UNKNOWN);'
require_text \
    "$cyttsp5_platform" \
    '#define CY_SLEEP_OWNER_UNKNOWN (CY_SLEEP_EASYWAKEUP + 1)'
require_text \
    "$cyttsp5_core" \
    'rollback_rc = cd->cpdata->power(cd->cpdata, 0, cd->dev, 0);'
require_text \
    "$cyttsp5_core" \
    'power_owned = power_mode != CY_SLEEP_PWD;'
require_text \
    "$cyttsp5_core" \
    'cd->last_sleep_mode = CY_SLEEP_EASYWAKEUP;'

awk '
    /static int cyttsp5_core_sleep_\(/ {
        in_sleep = 1
    }
    in_sleep && /easy_wakeup_enable[[:space:]]*=/ {
        assignments++
    }
    in_sleep && /mutex_lock\(&cd->system_lock\);/ && !transition_lock {
        transition_lock = 1
        next
    }
    transition_lock && /cd->sleep_state = SS_SLEEPING;/ {
        transition_started = 1
        next
    }
    transition_started &&
        /easy_wakeup_enable = !!cd->easy_wakeup_enable;/ {
        snapshot = 1
        next
    }
    snapshot && /mutex_unlock\(&cd->system_lock\);/ {
        protected_snapshot = 1
    }
    /^static int cyttsp5_wakeup_host\(/ {
        exit
    }
    END {
        exit protected_snapshot && assignments == 1 ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 easy-wake policy is not an immutable system_lock snapshot" >&2
    exit 1
}

awk '
    /int cyttsp5_probe\(const struct cyttsp5_bus_ops/ {
        in_probe = 1
    }
    in_probe && /cd->easy_wakeup_enable = 0;/ {
        default_off = 1
    }
    in_probe && /cd->last_sleep_mode = CY_SLEEP_EASYWAKEUP;/ {
        initial_owned = 1
    }
    initial_owned && /dev_set_drvdata\(dev, cd\);/ {
        published_before_bind = 1
        exit
    }
    END {
        exit default_off && published_before_bind ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 initial sleep mode does not represent enabled regulator refs" >&2
    exit 1
}

awk '
    /static int cyttsp5_put_device_into_sleep_\(/ {
        in_helper = 1
        next
    }
    in_helper && /cd->easy_wakeup_enable/ {
        direct_read = 1
    }
    in_helper && /flag \|= !easy_wakeup_enable;/ {
        snapshot_read = 1
    }
    in_helper && /static int cyttsp5_core_sleep_\(/ {
        exit
    }
    END {
        exit snapshot_read && !direct_read ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 sleep helper rereads the mutable easy-wake policy" >&2
    exit 1
}

if grep -Eq '(^|[^!])!cd->easy_wakeup_enable' "$source_dir/$cyttsp5_core"; then
    echo "CYTTSP5 still has a direct negated easy-wake policy read" >&2
    exit 1
fi
if grep -Fq 'cd->easy_wakeup_enable = 1;' "$source_dir/$cyttsp5_core"; then
    echo "CYTTSP5 probe enables easy-wake before a demand lease" >&2
    exit 1
fi

fg_gen3=drivers/power/supply/qcom/qpnp-fg-gen3.c
require_text \
    "$fg_gen3" \
    'static int fg_get_cycle_count(struct fg_chip *chip, int *count)'
require_text \
    "$fg_gen3" \
    'case POWER_SUPPLY_PROP_CYCLE_COUNT:'
require_text \
    "$fg_gen3" \
    'rc = fg_get_cycle_count(chip, &pval->intval);'
require_text \
    "$fg_gen3" \
    'case POWER_SUPPLY_PROP_CYCLE_COUNTS:'
require_text \
    "$fg_gen3" \
    'pval->strval = fg_get_cycle_counts(chip);'
require_text \
    "$fg_gen3" \
    'if (irq_index == IMA_RDY_IRQ)'
require_text \
    "$fg_gen3" \
    'continue;'

awk '
    /static int fg_register_interrupts\(/ {
        in_register = 1
    }
    in_register && /if \(irq_index == IMA_RDY_IRQ\)/ {
        in_skip = 1
    }
    in_skip && /continue;/ {
        skipped = 1
        in_skip = 0
    }
    END {
        exit skipped ? 0 : 1
    }
' "$source_dir/$fg_gen3" || {
    echo "Fuel-gauge IMA-ready interrupt is still requested" >&2
    exit 1
}

awk '
    /static int cyttsp5_core_sleep_\(/ {
        in_sleep = 1
    }
    in_sleep && /rc = enable_irq_wake\(cd->irq\);/ {
        attempted = 1
        next
    }
    attempted && /if \(rc\)/ {
        failure_checked = 1
        next
    }
    failure_checked && /cd->sleep_state = SS_SLEEP_OFF;/ {
        transition_reverted = 1
        next
    }
    transition_reverted && /cd->irq_wake = true;/ {
        truthfully_marked = 1
        exit
    }
    END {
        exit truthfully_marked ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 IRQ-wake failure path can report an unarmed wake source" >&2
    exit 1
}

awk '
    /static ssize_t cyttsp5_easy_wakeup__enable_store/ {
        in_store = 1
    }
    in_store && /if \(value > 1\)/ {
        range_checked = 1
    }
    range_checked && /if \(cd->sleep_state != SS_SLEEP_OFF\)/ {
        state_checked = 1
    }
    state_checked && /ret = -EBUSY;/ {
        busy_rejected = 1
    }
    busy_rejected && /cd->easy_wakeup_enable = !!value;/ {
        accepted_only_while_awake = 1
        exit
    }
    END {
        exit accepted_only_while_awake ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 easy-wake store is not serialized with blank state" >&2
    exit 1
}

awk '
    /static int cyttsp5_sleep\(struct cyttsp5_core_platform_data/ {
        in_sleep = 1
        next
    }
    in_sleep && /pinctrl_released = true;/ {
        pinctrl_tracked = 1
    }
    in_sleep && /vddio_disabled = true;/ {
        vddio_tracked = 1
    }
    in_sleep && /vdd_disabled = true;/ {
        vdd_tracked = 1
    }
    in_sleep && /bus_pullup_disabled = true;/ {
        bus_tracked = 1
    }
    in_sleep && /^rollback:/ {
        in_rollback = 1
    }
    in_rollback && /if \(bus_pullup_disabled\)/ {
        restore_order = 1
    }
    restore_order == 1 && /regulator_enable\(pdata->bus_pullup_reg\)/ {
        restore_order = 2
    }
    restore_order == 2 && /bus_pullup_disabled = false;/ {
        bus_ref_reacquired = 1
    }
    bus_ref_reacquired && /if \(vdd_disabled\)/ {
        restore_order = 3
    }
    restore_order == 3 && /regulator_enable\(pdata->vdd_reg\)/ {
        restore_order = 4
    }
    restore_order == 4 && /vdd_disabled = false;/ {
        vdd_ref_reacquired = 1
    }
    vdd_ref_reacquired && /if \(vddio_disabled\)/ {
        restore_order = 5
    }
    restore_order == 5 && /regulator_enable\(pdata->vddio_reg\)/ {
        restore_order = 6
    }
    restore_order == 6 && /vddio_disabled = false;/ {
        vddio_ref_reacquired = 1
    }
    vddio_ref_reacquired && /if \(pinctrl_released\)/ {
        restore_order = 7
    }
    restore_order == 7 && /"pmx_ts_active"/ {
        rollback_complete = 1
        exit
    }
    END {
        exit pinctrl_tracked && vddio_tracked && vdd_tracked &&
            bus_tracked && bus_ref_reacquired && vdd_ref_reacquired &&
            vddio_ref_reacquired && rollback_complete ? 0 : 1
    }
' "$source_dir/$cyttsp5_platform" || {
    echo "CYTTSP5 platform sleep rollback is not completed in reverse order" >&2
    exit 1
}

awk '
    /static int cyttsp5_sleep/ {
        in_sleep = 1
    }
    in_sleep && /cyttsp5_set_power_mode\(dev, CY_SLEEP_PWD\);/ {
        success_off = 1
    }
    in_sleep && /^rollback:/ {
        in_rollback = 1
    }
    in_rollback && /rollback_failed = true;/ {
        rollback_failed_seen = 1
    }
    in_rollback && /cyttsp5_set_power_mode\(dev, CY_SLEEP_OWNER_UNKNOWN\);/ {
        rollback_unknown = 1
    }
    in_rollback && /pdata->vdd_reg && !vdd_disabled/ {
        remaining_refs_encoded = 1
    }
    remaining_refs_encoded &&
        /CY_SLEEP_EASYWAKEUP : CY_SLEEP_PWD/ {
        rollback_complete_published = 1
    }
    in_rollback && /return rollback_failed \? -EOWNERDEAD : rc;/ {
        ownership_unknown_returned = 1
    }
    /int cyttsp5_power/ {
        exit
    }
    END {
        exit success_off && rollback_unknown &&
            remaining_refs_encoded && rollback_complete_published &&
            rollback_failed_seen &&
            ownership_unknown_returned ? 0 : 1
    }
' "$source_dir/$cyttsp5_platform" || {
    echo "CYTTSP5 sleep does not publish the exact remaining power state" >&2
    exit 1
}

awk '
    /static int cyttsp5_wakeup/ {
        in_wakeup = 1
    }
    in_wakeup && /regulator_enable\(pdata->vdd_reg\)/ {
        vdd_enable = 1
    }
    vdd_enable && /vdd_enabled = true;/ {
        vdd_tracked = 1
    }
    in_wakeup && /regulator_enable\(pdata->vddio_reg\)/ {
        vddio_enable = 1
    }
    vddio_enable && /vddio_enabled = true;/ {
        vddio_tracked = 1
    }
    in_wakeup && /regulator_enable\(pdata->bus_pullup_reg\)/ {
        bus_enable = 1
    }
    bus_enable && /bus_pullup_enabled = true;/ {
        bus_tracked = 1
    }
    in_wakeup && /pinctrl_configure\(dev, pdata->pinctrl, "pmx_ts_active"\)/ {
        pinctrl_enable = 1
    }
    pinctrl_enable && /pinctrl_active = true;/ {
        pinctrl_tracked = 1
    }
    in_wakeup && /rc = cyttsp5_xres\(pdata,dev\);/ {
        reset_attempted = 1
    }
    reset_attempted && /goto rollback;/ {
        reset_checked = 1
    }
    in_wakeup && /^rollback:/ {
        in_rollback = 1
    }
    in_rollback && /if \(pinctrl_active\)/ {
        rollback_order = 1
    }
    rollback_order == 1 && /"pmx_ts_release"/ {
        rollback_order = 2
    }
    rollback_order == 2 && /if \(bus_pullup_enabled\)/ {
        rollback_order = 3
    }
    rollback_order == 3 && /regulator_disable\(pdata->bus_pullup_reg\)/ {
        rollback_order = 4
    }
    rollback_order == 4 && /bus_pullup_enabled = false;/ {
        bus_ref_released = 1
    }
    bus_ref_released && /if \(vddio_enabled\)/ {
        rollback_order = 5
    }
    rollback_order == 5 && /regulator_disable\(pdata->vddio_reg\)/ {
        rollback_order = 6
    }
    rollback_order == 6 && /vddio_enabled = false;/ {
        vddio_ref_released = 1
    }
    vddio_ref_released && /if \(vdd_enabled\)/ {
        rollback_order = 7
    }
    rollback_order == 7 && /regulator_disable\(pdata->vdd_reg\)/ {
        rollback_order = 8
    }
    rollback_order == 8 && /vdd_enabled = false;/ {
        vdd_ref_released = 1
    }
    rollback_order == 8 &&
        /cyttsp5_set_power_mode\(dev, CY_SLEEP_OWNER_UNKNOWN\);/ {
        rollback_unknown = 1
    }
    rollback_order == 8 &&
        /CY_SLEEP_EASYWAKEUP : CY_SLEEP_PWD/ {
        rollback_complete = 1
    }
    in_wakeup && /cyttsp5_set_power_mode\(dev, CY_SLEEP_EASYWAKEUP\);/ {
        success_owned = 1
    }
    in_rollback && /rollback_failed = true;/ {
        rollback_failed_seen = 1
    }
    in_rollback && /return rollback_failed \? -EOWNERDEAD : rc;/ {
        ownership_unknown_returned = 1
    }
    /static int cyttsp5_sleep/ {
        exit
    }
    END {
        exit vdd_tracked && vddio_tracked && bus_tracked &&
            pinctrl_tracked && reset_checked &&
            bus_ref_released && vddio_ref_released && vdd_ref_released &&
            success_owned && rollback_failed_seen && rollback_unknown &&
            rollback_complete && ownership_unknown_returned ? 0 : 1
    }
' "$source_dir/$cyttsp5_platform" || {
    echo "CYTTSP5 wake rollback does not balance each successful acquisition" >&2
    exit 1
}

awk '
    /static int cyttsp5_core_poweroff_device_\(/ {
        in_poweroff = 1
    }
    in_poweroff && /rc = cyttsp5_drain_irq_wake_\(cd\);/ {
        wake_depth_drained = 1
    }
    wake_depth_drained && /return rc;/ {
        wake_failure_blocked = 1
    }
    in_poweroff && /irq_disabled = true;/ {
        disabled_here = 1
    }
    disabled_here && /if \(rc\)/ {
        failure_checked = 1
    }
    failure_checked && /enable_irq\(cd->irq\);/ {
        irq_restored = 1
    }
    irq_restored && /if \(rc == -EOWNERDEAD\)/ {
        ownership_fault_checked = 1
    }
    ownership_fault_checked &&
        /cyttsp5_set_power_ownership_unknown_\(cd\);/ {
        ownership_fault_preserved = 1
    }
    irq_restored && /static int cyttsp5_core_sleep_\(/ {
        in_sleep = 1
        in_poweroff = 0
    }
    in_sleep && /rc = cyttsp5_core_poweroff_device_\(cd\);/ {
        physical_attempt = 1
    }
    physical_attempt && /if \(rc\)/ {
        physical_failure_checked = 1
    }
    physical_failure_checked &&
        /cd->sleep_state = rc == -EOWNERDEAD \?/ {
        fault_state_selected = 1
    }
    fault_state_selected &&
        /SS_SLEEP_ON : SS_SLEEP_OFF;/ {
        fault_vs_awake_preserved = 1
    }
    fault_vs_awake_preserved && /return rc;/ {
        failed_returned = 1
    }
    failed_returned && /cd->last_sleep_mode = CY_SLEEP_PWD;/ {
        sleep_committed = 1
    }
    sleep_committed && /static int cyttsp5_core_sleep\(/ {
        exit
    }
    END {
        exit wake_depth_drained && wake_failure_blocked &&
            irq_restored && ownership_fault_preserved &&
            fault_vs_awake_preserved && failed_returned &&
            sleep_committed ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 physical poweroff collapses ownership fault into awake" >&2
    exit 1
}

awk '
    /static int cyttsp5_core_sleep_\(/ {
        in_sleep = 1
    }
    in_sleep && /cyttsp5_put_device_into_sleep_\(cd, easy_wakeup_enable\)/ {
        controller_sleep = 1
    }
    controller_sleep && /cd->sleep_state = SS_SLEEP_OFF;/ {
        unsafe_rollback = 1
    }
    controller_sleep && /disable_irq_wake\(cd->irq\)/ {
        unsafe_rollback = 1
    }
    controller_sleep && /cd->last_sleep_mode = CY_SLEEP_EASYWAKEUP;/ {
        intended_mode = 1
    }
    intended_mode && /cd->sleep_state = SS_SLEEP_ON;/ {
        conservative_state = 1
        exit
    }
    END {
        exit conservative_state && !unsafe_rollback ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 controller sleep error clears the wakeable sleeping state" >&2
    exit 1
}

awk '
    /static int cyttsp5_drain_irq_wake_\(/ {
        in_drain = 1
    }
    in_drain && /if \(cd->irq_wake\)/ {
        retained_depth_checked = 1
    }
    retained_depth_checked && /rc = disable_irq_wake\(cd->irq\);/ {
        disable_attempted = 1
    }
    disable_attempted && /if \(!rc\)/ {
        disable_succeeded = 1
    }
    disable_succeeded && /cd->irq_wake = false;/ {
        depth_cleared = 1
    }
    depth_cleared && /return rc;/ {
        result_returned = 1
        exit
    }
    END {
        exit retained_depth_checked && disable_attempted &&
            disable_succeeded && depth_cleared &&
            result_returned ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 IRQ-wake cleanup clears depth before disable succeeds" >&2
    exit 1
}

awk '
    /static int cyttsp5_core_poweron_device_\(/ {
        in_poweron = 1
    }
    in_poweron && /bool irq_enabled = cd->irq_enabled;/ {
        previous_irq = 1
    }
    previous_irq && /rc = cyttsp5_drain_irq_wake_\(cd\);/ {
        wake_depth_drained = 1
    }
    wake_depth_drained && /if \(rc\)/ {
        wake_failure_checked = 1
    }
    wake_failure_checked && /goto exit;/ {
        wake_failure_blocked = 1
    }
    wake_failure_blocked &&
        /rc = cd->cpdata->power\(cd->cpdata, 1, dev, 0\);/ {
        poweron_attempted = 1
    }
    poweron_attempted && /if \(rc\)/ {
        poweron_failure_checked = 1
    }
    in_poweron && /rc = _fast_startup\(cd\);/ {
        startup = 1
    }
    startup && /if \(rc && !irq_enabled\)/ {
        failure_rollback = 1
    }
    failure_rollback && /cd->irq_enabled = false;/ {
        irq_state_rolled_back = 1
    }
    irq_state_rolled_back && /disable_irq_nosync\(cd->irq\);/ {
        irq_rolled_back = 1
    }
    startup && /if \(rc\) {/ {
        startup_failure_checked = 1
    }
    startup_failure_checked &&
        /rollback_rc = cd->cpdata->power\(cd->cpdata, 0, cd->dev, 0\);/ {
        refs_rolled_back = 1
    }
    refs_rolled_back && /if \(rollback_rc\)/ {
        rollback_failure_checked = 1
    }
    rollback_failure_checked && /rc = -EOWNERDEAD;/ {
        ownership_unknown_returned = 1
    }
    /^static int cyttsp5_core_wake_\(/ {
        if (in_poweron)
            exit
    }
    END {
        exit poweron_failure_checked && wake_failure_blocked &&
            previous_irq && startup &&
            startup_failure_checked && irq_state_rolled_back &&
            irq_rolled_back && refs_rolled_back &&
            rollback_failure_checked && ownership_unknown_returned ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 startup failure does not roll back power ownership" >&2
    exit 1
}

awk '
    /static int cyttsp5_core_wake_\(/ {
        in_wake = 1
    }
    in_wake && /power_mode = cd->last_sleep_mode;/ {
        power_snapshot = 1
    }
    power_snapshot && /power_mode == CY_SLEEP_OWNER_UNKNOWN/ {
        ownership_fault_checked = 1
    }
    ownership_fault_checked && /return -EOWNERDEAD;/ {
        ownership_fault_blocked = 1
    }
    ownership_fault_blocked &&
        /cd->sleep_state = SS_WAKING;/ {
        retry_transition = 1
    }
    retry_transition &&
        /rc = cyttsp5_drain_irq_wake_\(cd\);/ {
        awake_cleanup = 1
    }
    awake_cleanup && /return rc \? rc : 1;/ {
        already_awake_result = 1
    }
    already_awake_result && /rc = cyttsp5_drain_irq_wake_\(cd\);/ {
        disable_attempted = 1
    }
    disable_attempted && /if \(!rc\)/ {
        disable_checked = 1
    }
    disable_checked && /rc = cyttsp5_core_wake_device_\(cd\);/ {
        controller_wake_after_cleanup = 1
    }
    controller_wake_after_cleanup && /if \(rc\)/ {
        failure_checked = 1
    }
    failure_checked && /cd->sleep_state = SS_SLEEP_ON;/ {
        sleeping_on_failure = 1
    }
    sleeping_on_failure && /cd->sleep_state = SS_SLEEP_OFF;/ {
        awake_on_success = 1
    }
    /^static int cyttsp5_core_wake\(/ {
        exit
    }
    END {
        exit ownership_fault_blocked && already_awake_result &&
            retry_transition && disable_checked &&
            controller_wake_after_cleanup &&
            sleeping_on_failure && awake_on_success ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 wake publishes awake after ownership or IRQ-wake failure" >&2
    exit 1
}

awk '
    /int cyttsp5_release\(struct cyttsp5_core_data \*cd\)/ {
        in_release = 1
    }
    in_release &&
        /wake_rc = cyttsp5_drain_irq_wake_\(cd\);/ {
        drain_attempts++
    }
    in_release && /if \(wake_rc\)/ {
        drain_failure_checked = 1
    }
    drain_failure_checked && /return wake_rc;/ {
        teardown_failed = 1
    }
    teardown_failed && /free_irq\(cd->irq, cd\);/ {
        irq_freed_after_drain = 1
        exit
    }
    END {
        exit drain_attempts >= 2 && teardown_failed &&
            irq_freed_after_drain ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 teardown frees an IRQ with retained wake depth" >&2
    exit 1
}

awk '
    /static int fb_notifier_callback/ {
        in_fb = 1
    }
    in_fb && /rc = cyttsp5_core_wake\(cd\);/ {
        wake_attempted = 1
    }
    wake_attempted && /if \(rc == -EOWNERDEAD\)/ {
        ownership_faulted = 1
    }
    ownership_faulted && /goto exit;/ {
        ownership_fault_blocked = 1
    }
    ownership_fault_blocked && /} else if \(rc < 0\) {/ {
        negative_fallback_only = 1
    }
    in_fb && /power_mode = cd->last_sleep_mode;/ {
        power_snapshot = 1
    }
    power_snapshot && /if \(power_mode == CY_SLEEP_OWNER_UNKNOWN\)/ {
        fallback_ownership_checked = 1
    }
    fallback_ownership_checked && /goto exit;/ {
        fallback_ownership_blocked = 1
    }
    fallback_ownership_blocked &&
        /power_owned = power_mode != CY_SLEEP_PWD;/ {
        ownership_checked = 1
    }
    ownership_checked && /if \(power_owned\)/ {
        owned_branch = 1
    }
    owned_branch && /fallback_rc = cyttsp5_core_poweroff_device_\(cd\);/ {
        poweroff_attempted = 1
    }
    poweroff_attempted && /if \(fallback_rc\)/ {
        poweroff_checked = 1
    }
    poweroff_checked && /goto exit;/ {
        poweroff_failure_blocked = 1
    }
    poweroff_failure_blocked && /cd->last_sleep_mode = CY_SLEEP_PWD;/ {
        pwd_before_retry = 1
    }
    pwd_before_retry &&
        /fallback_rc = cyttsp5_core_poweron_device_\(cd\);/ {
        poweron_attempted = 1
    }
    poweron_attempted && /if \(fallback_rc == -EOWNERDEAD\)/ {
        ownerdead_blocked = 1
    }
    ownerdead_blocked && /goto exit;/ {
        ownerdead_recovery_blocked = 1
    }
    ownerdead_recovery_blocked && /} else if \(fallback_rc\) {/ {
        poweron_checked = 1
    }
    poweron_checked && /goto exit;/ {
        poweron_failure_blocked = 1
    }
    poweron_failure_blocked && /cd->sleep_state = SS_SLEEP_OFF;/ {
        state_committed = 1
    }
    state_committed && /call_atten_cb\(cd, CY_ATTEN_RESUME/ {
        resume_after_recovery = 1
    }
    resume_after_recovery && /cd->fb_state = FB_ON;/ {
        fb_committed = 1
        exit
    }
    END {
        exit wake_attempted && ownership_fault_blocked &&
            negative_fallback_only && fallback_ownership_blocked &&
            ownership_checked &&
            owned_branch && poweroff_checked &&
            poweroff_failure_blocked && pwd_before_retry &&
            poweron_attempted && ownerdead_recovery_blocked &&
            poweron_failure_blocked && state_committed &&
            resume_after_recovery && fb_committed ? 0 : 1
    }
' "$source_dir/$cyttsp5_core" || {
    echo "CYTTSP5 fallback publishes awake before verified recovery" >&2
    exit 1
}

if [ -n "$touch_patch" ]; then
    if [ ! -r "$touch_patch" ]; then
        echo "Missing touch hardening patch: $touch_patch" >&2
        exit 1
    fi
    awk '
        /^diff --git / {
            changed_files++
            if ($0 == "diff --git a/drivers/input/touchscreen/cyttsp5/cyttsp5_core.c b/drivers/input/touchscreen/cyttsp5/cyttsp5_core.c")
                core_patch++
            else if ($0 == "diff --git a/drivers/input/touchscreen/cyttsp5/cyttsp5_platform.c b/drivers/input/touchscreen/cyttsp5/cyttsp5_platform.c")
                platform_patch++
            else
                unrelated = 1
        }
        END {
            exit changed_files == 2 && core_patch == 1 &&
                platform_patch == 1 && !unrelated ? 0 : 1
        }
    ' "$touch_patch" || {
        echo "Touch hardening patch contains unrelated USB/WCNSS paths" >&2
        exit 1
    }
fi

if [ -n "$fuel_gauge_cycle_patch" ]; then
    if [ ! -r "$fuel_gauge_cycle_patch" ]; then
        echo "Missing fuel-gauge cycle-count patch: $fuel_gauge_cycle_patch" >&2
        exit 1
    fi
    awk '
        /^diff --git / {
            changed_files++
            if ($0 == "diff --git a/drivers/power/supply/qcom/qpnp-fg-gen3.c b/drivers/power/supply/qcom/qpnp-fg-gen3.c")
                fg_patch++
            else
                unrelated = 1
        }
        END {
            exit changed_files == 1 && fg_patch == 1 && !unrelated ? 0 : 1
        }
    ' "$fuel_gauge_cycle_patch" || {
        echo "Fuel-gauge patch contains unrelated kernel paths" >&2
        exit 1
    }
fi

if [ -n "$fuel_gauge_ima_patch" ]; then
    if [ ! -r "$fuel_gauge_ima_patch" ]; then
        echo "Missing fuel-gauge IMA-ready patch: $fuel_gauge_ima_patch" >&2
        exit 1
    fi
    awk '
        /^diff --git / {
            changed_files++
            if ($0 == "diff --git a/drivers/power/supply/qcom/qpnp-fg-gen3.c b/drivers/power/supply/qcom/qpnp-fg-gen3.c")
                fg_patch++
            else
                unrelated = 1
        }
        END {
            exit changed_files == 1 && fg_patch == 1 && !unrelated ? 0 : 1
        }
    ' "$fuel_gauge_ima_patch" || {
        echo "Fuel-gauge IMA-ready patch contains unrelated kernel paths" >&2
        exit 1
    }
fi

if [ -n "$usb_ffs_autopm_patch" ]; then
    if [ ! -r "$usb_ffs_autopm_patch" ]; then
        echo "Missing FunctionFS autopm patch: $usb_ffs_autopm_patch" >&2
        exit 1
    fi
    grep -Fq 'config BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND' "$usb_ffs_autopm_patch" &&
    grep -Fq 'IS_ENABLED(CONFIG_BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND)' "$usb_ffs_autopm_patch" &&
    grep -Fq 'spin_lock_irqsave(&ffs->autopm_lock, flags);' "$usb_ffs_autopm_patch" &&
    [ "$(grep -c '^+.*usb_gadget_autopm_get_async' "$usb_ffs_autopm_patch")" -eq 2 ] &&
    [ "$(grep -c '^+.*usb_gadget_autopm_put_async' "$usb_ffs_autopm_patch")" -eq 2 ] &&
    grep -Fq 'ret = usb_gadget_autopm_get_async(ffs->gadget);' "$usb_ffs_autopm_patch" &&
    ! grep -q 'usb_gadget_vbus_draw' "$usb_ffs_autopm_patch" || {
        echo "FunctionFS autopm patch lost its lock, gate or balanced get/put" >&2
        exit 1
    }
    if grep '^diff --git ' "$usb_ffs_autopm_patch" | grep -Evq 'a/drivers/usb/gadget/(Kconfig|function/f_fs\.c|function/u_fs\.h) '; then
        echo "FunctionFS autopm patch contains unrelated kernel paths" >&2
        exit 1
    fi
fi

echo "Validated Beluga USB/WCNSS, CYTTSP5 and fuel-gauge candidate source invariants in $source_dir"
