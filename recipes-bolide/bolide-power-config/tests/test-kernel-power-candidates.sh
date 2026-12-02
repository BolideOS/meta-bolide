#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
LAYER_ROOT=$(cd "$BASE/../.." && pwd)
META_SMARTWATCH=$(cd "$LAYER_ROOT/../meta-smartwatch" && pwd)
KERNEL_FILES="$META_SMARTWATCH/meta-beluga/recipes-kernel/linux/files"
USB_PATCH="$KERNEL_FILES/0018-usb-otg-gate-LPM-on-device-suspend.patch"
WCNSS_PATCH="$KERNEL_FILES/0019-wcnss-add-graceful-PIL-control.patch"
WCNSS_REVIEW_PATCH="$KERNEL_FILES/0020-wcnss-PIL-control-device-ownership.patch"
WCNSS_LIFETIME_PATCH="$KERNEL_FILES/0021-wcnss-serialize-trigger-and-remove.patch"
WCNSS_FREEZER_PATCH="$KERNEL_FILES/0022-wcnss-control-freezer-safe.patch"
WCNSS_NOTIFIER_PATCH="$KERNEL_FILES/0023-wcnss-keep-suspend-notifier-during-teardown.patch"
FG_CYCLE_PATCH="$LAYER_ROOT/recipes-kernel/linux/linux-beluga/0025-fuel-gauge-handle-scalar-cycle-count.patch"
FG_IMA_PATCH="$LAYER_ROOT/recipes-kernel/linux/linux-beluga/0026-fuel-gauge-skip-unused-ima-ready-irq.patch"
AUDIO_AUTOLOAD_POLICY="$BASE/bolide-power-config/20-bolide-audio-autoload.conf"
POWER_OPTIMIZE="$BASE/bolide-power-config/power-optimize.sh"

sh "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/verify-power-config.sh" \
    "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/power-optimize.cfg"

if grep -Eq '/sys/bus/msm_subsys/.*/shutdown|/sys/.*/force_shutdown' \
    "$POWER_OPTIMIZE"; then
    echo "boot power optimization bypasses the modem lifecycle bundle" >&2
    exit 1
fi

for module in \
    audio_apr \
    audio_adsp_loader \
    audio_q6 \
    audio_platform \
    audio_machine_msm8909 \
    audio_machine_msm8909_bg \
    audio_wglink \
    audio_wcd_core
do
    grep -Fxq "blacklist $module" "$AUDIO_AUTOLOAD_POLICY" ||
        {
            echo "audio autoload root is not blacklisted: $module" >&2
            exit 1
        }
done
if grep -Eq '^install[[:space:]]+audio_|^options[[:space:]]+audio_' \
    "$AUDIO_AUTOLOAD_POLICY"; then
    echo "audio autoload policy overrides explicit module loading" >&2
    exit 1
fi

grep -Fq \
    'config BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND' \
    "$USB_PATCH"
grep -Fq \
    'IS_ENABLED(CONFIG_BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND)' \
    "$USB_PATCH"
grep -Fq \
    'qcom,hsusb-otg-lpm-on-dev-suspend;' \
    "$USB_PATCH"
grep -Fq \
    'config BOLIDE_BELUGA_WCNSS_PIL_CONTROL' \
    "$WCNSS_PATCH"
grep -Fq \
    'subsystem_put(penv->pil)' \
    "$WCNSS_PATCH"
grep -Fq \
    'penv->pil_control_initialized = true' \
    "$WCNSS_PATCH"
grep -Fq \
    'penv->pil_control_ready = true' \
    "$WCNSS_PATCH"
grep -Fq \
    'return -EAGAIN' \
    "$WCNSS_PATCH"
grep -Fq \
    'active = penv->pil_control_ready && penv->pil' \
    "$WCNSS_PATCH"
grep -Fq \
    'struct wcnss_pil_control' \
    "$WCNSS_REVIEW_PATCH"
grep -Fq \
    'platform_get_drvdata(pdev)' \
    "$WCNSS_REVIEW_PATCH"
grep -Fq \
    'wcnss_pil_control_destroy(platform_get_drvdata(pdev))' \
    "$WCNSS_REVIEW_PATCH"
grep -Fq \
    'cancel_delayed_work_sync(&penv->wcnss_pm_qos_del_req)' \
    "$WCNSS_REVIEW_PATCH"
grep -Fq \
    'wcnss_file_lifetime_get' \
    "$WCNSS_LIFETIME_PATCH"
grep -Fq \
    'wcnss_stop_accepting_opens' \
    "$WCNSS_LIFETIME_PATCH"
grep -Fq \
    'complete_all(&penv->trigger_done)' \
    "$WCNSS_LIFETIME_PATCH"
grep -Fq \
    'down_read_trylock(&wcnss_pm_sem)' \
    "$WCNSS_FREEZER_PATCH"
grep -Fq \
    'WCNSS_PIL_PM_TRY' \
    "$WCNSS_FREEZER_PATCH"
grep -Fq \
    'wait_for_completion(&wcnss_file_drained)' \
    "$WCNSS_FREEZER_PATCH"
grep -Fq \
    'ret = rc;' \
    "$WCNSS_FREEZER_PATCH"
grep -Fq -- \
    '+	unregister_pm_notifier(&wcnss_pm_notifier);' \
    "$WCNSS_NOTIFIER_PATCH"
grep -Fq -- \
    '-	unregister_pm_notifier(&wcnss_pm_notifier);' \
    "$WCNSS_NOTIFIER_PATCH"
grep -Fq \
    'file://0025-fuel-gauge-handle-scalar-cycle-count.patch' \
    "$LAYER_ROOT/recipes-kernel/linux/linux-beluga_p.bbappend"
grep -Fq \
    'case POWER_SUPPLY_PROP_CYCLE_COUNT:' \
    "$FG_CYCLE_PATCH"
grep -Fq \
    'rc = fg_get_cycle_count(chip, &pval->intval);' \
    "$FG_CYCLE_PATCH"
grep -Fq \
    '+	POWER_SUPPLY_PROP_CYCLE_COUNT,' \
    "$FG_CYCLE_PATCH"
grep -Fq \
    'file://0026-fuel-gauge-skip-unused-ima-ready-irq.patch' \
    "$LAYER_ROOT/recipes-kernel/linux/linux-beluga_p.bbappend"
grep -Fq \
    '+			if (irq_index == IMA_RDY_IRQ)' \
    "$FG_IMA_PATCH"
grep -Fq \
    '+				continue;' \
    "$FG_IMA_PATCH"
[ "$(grep -c '^diff --git ' "$FG_CYCLE_PATCH")" -eq 1 ] || {
    echo "fuel-gauge cycle-count patch is not single-file" >&2
    exit 1
}
[ "$(grep -c '^diff --git ' "$FG_IMA_PATCH")" -eq 1 ] || {
    echo "fuel-gauge IMA-ready patch is not single-file" >&2
    exit 1
}
if grep -q '^+.*penv = NULL' "$WCNSS_LIFETIME_PATCH"; then
    echo "WCNSS trigger failure invalidates penv before remove" >&2
    exit 1
fi
if grep -q '^+.*boot_wcnss_obj' "$WCNSS_REVIEW_PATCH"; then
    echo "review patch retains the global WCNSS control owner" >&2
    exit 1
fi
awk '
    /wcnss_disable_pc_remove_req\(\);/ {
        after_cleanup = 1
        next
    }
    after_cleanup && /pil_control_initialized = true/ {
        initialized = 1
    }
    after_cleanup && initialized && /pil_control_ready = true/ {
        ready = 1
        exit
    }
    END {
        exit ready ? 0 : 1
    }
' "$WCNSS_PATCH" || {
    echo "WCNSS PIL readiness can be published before trigger completion" >&2
    exit 1
}

if grep -Eq 'qcom,pil-force-shutdown|qcom,always-on|easy_wakeup_gesture|adbd' \
    "$USB_PATCH" "$WCNSS_PATCH" "$WCNSS_REVIEW_PATCH" \
    "$WCNSS_LIFETIME_PATCH" "$WCNSS_FREEZER_PATCH" \
    "$WCNSS_NOTIFIER_PATCH"; then
    echo "candidate patch touches force shutdown, rails, easy wake or ADB" >&2
    exit 1
fi

echo "kernel candidate source policy tests: ok"
