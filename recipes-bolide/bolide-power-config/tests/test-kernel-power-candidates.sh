#!/bin/sh

set -eu

FFS_TMP=$(mktemp -d)
trap 'rm -rf "$FFS_TMP"' EXIT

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
FFS_PATCH="$LAYER_ROOT/recipes-kernel/linux/linux-beluga/0027-usb-f_fs-release-autopm-on-bus-suspend.patch"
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

grep -Fq 'file://0027-usb-f_fs-release-autopm-on-bus-suspend.patch' \
    "$LAYER_ROOT/recipes-kernel/linux/linux-beluga_p.bbappend"
if grep -q 'BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND' \
    "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/power-optimize.cfg"; then
    echo "FunctionFS bus-suspend candidate must not be enabled by default" >&2
    exit 1
fi
printf 'CONFIG_BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND=y\n' > "$FFS_TMP/on.cfg"
if sh "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/verify-power-config.sh" \
    "$FFS_TMP/on.cfg" >/dev/null 2>&1; then
    echo "config verifier accepted the default-off FunctionFS option" >&2
    exit 1
fi
sh "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/verify-power-config.sh" \
    "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/power-optimize.cfg" \
    --qualify-ffs-suspend >/dev/null 2>&1 && {
    echo "qualification mode accepted a config without the option" >&2
    exit 1
}
{ cat "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/power-optimize.cfg"
  cat "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/qualify-ffs-bus-suspend.cfg"
} > "$FFS_TMP/qual.cfg"
sh "$LAYER_ROOT/recipes-kernel/linux/linux-beluga/verify-power-config.sh" \
    "$FFS_TMP/qual.cfg" --qualify-ffs-suspend >/dev/null
# A reused ${B}/.config must follow the requested mode in both directions.
KDIR=$LAYER_ROOT/recipes-kernel/linux/linux-beluga
BBAPPEND=$LAYER_ROOT/recipes-kernel/linux/linux-beluga_p.bbappend
grep -q 'file://production-ffs-bus-suspend.cfg' "$BBAPPEND"
grep -q 'FFS_FRAGMENT="${BELUGA_PRODUCTION_FFS_CONFIG}"' "$BBAPPEND"
MERGE=$LAYER_ROOT/../asteroid/build/tmp/work-shared/beluga/kernel-source/scripts/kconfig/merge_config.sh
if [ -r "$MERGE" ]; then
    cp "$KDIR/power-optimize.cfg" "$FFS_TMP/.config"
    merge() {
        KCONFIG_CONFIG="$FFS_TMP/.config" sh "$MERGE" -m -O "$FFS_TMP" \
            "$FFS_TMP/.config" "$1" >/dev/null 2>&1
    }
    check() { sh "$KDIR/verify-power-config.sh" "$FFS_TMP/.config" "$@" >/dev/null; }
    merge "$KDIR/production-ffs-bus-suspend.cfg"; check
    merge "$KDIR/qualify-ffs-bus-suspend.cfg"; check --qualify-ffs-suspend
    merge "$KDIR/production-ffs-bus-suspend.cfg"; check
    check --qualify-ffs-suspend 2>/dev/null && {
        echo "production reset left the option enabled" >&2; exit 1; }
    merge "$KDIR/qualify-ffs-bus-suspend.cfg"; check --qualify-ffs-suspend
    check 2>/dev/null && {
        echo "qualification merge did not enable the option" >&2; exit 1; }
else
    echo "merge_config.sh not found; skipping config sequencing check" >&2
fi
sed -n '/^+static int ffs_autopm_update/,/^+}/p' "$FFS_PATCH" |
    sed 's/^+//' > "$FFS_TMP/ffs_autopm_update.inc"
[ -s "$FFS_TMP/ffs_autopm_update.inc" ]
for gate in 0 1; do
    cc -Wall -Werror -I"$FFS_TMP" -DFFS_GATE=$gate -o "$FFS_TMP/life$gate" \
        "$BASE/tests/ffs-autopm-lifecycle.c"
    "$FFS_TMP/life$gate"
done

sed -n '/^configure_gpu_wake_level()/,/^}/p' "$POWER_OPTIMIZE" \
    > "$FFS_TMP/gpu-wake-policy.sh"
[ -s "$FFS_TMP/gpu-wake-policy.sh" ]
(
    . "$FFS_TMP/gpu-wake-policy.sh"
    gpu=$FFS_TMP/gpu
    mkdir "$gpu"
    printf '3\n' > "$gpu/num_pwrlevels"
    printf '19 200 307\n' > "$gpu/freq_table_mhz"
    printf '1\n' > "$gpu/default_pwrlevel"
    configure_gpu_wake_level "$gpu"
    [ "$(cat "$gpu/default_pwrlevel")" = 2 ]

    printf '2\n' > "$gpu/num_pwrlevels"
    printf '307 200\n' > "$gpu/freq_table_mhz"
    configure_gpu_wake_level "$gpu"
    [ "$(cat "$gpu/default_pwrlevel")" = 0 ]

    for bad_table in '307 200 19' '307 invalid' ''; do
        printf '%s\n' "$bad_table" > "$gpu/freq_table_mhz"
        printf '1\n' > "$gpu/default_pwrlevel"
        if configure_gpu_wake_level "$gpu" 2>/dev/null; then
            echo "GPU wake policy accepted an invalid frequency table" >&2
            exit 1
        fi
        [ "$(cat "$gpu/default_pwrlevel")" = 1 ]
    done
    printf '307 200\n' > "$gpu/freq_table_mhz"
    printf 'invalid\n' > "$gpu/num_pwrlevels"
    if configure_gpu_wake_level "$gpu" 2>/dev/null; then
        echo "GPU wake policy accepted an invalid count" >&2
        exit 1
    fi
    [ "$(cat "$gpu/default_pwrlevel")" = 1 ]

    printf '2\n' > "$gpu/num_pwrlevels"
    rm "$gpu/default_pwrlevel"
    mkdir "$gpu/default_pwrlevel"
    if configure_gpu_wake_level "$gpu" 2>/dev/null; then
        echo "GPU wake policy accepted a failed write" >&2
        exit 1
    fi
    rmdir "$gpu/default_pwrlevel"
    ln -s /dev/null "$gpu/default_pwrlevel"
    if configure_gpu_wake_level "$gpu" 2>/dev/null; then
        echo "GPU wake policy accepted a failed readback" >&2
        exit 1
    fi
)

sed -n '/^check_gpu_power_levels()/,/^}/p' "$KDIR/verify-power-source.sh" \
    > "$FFS_TMP/gpu-source-policy.sh"
[ -s "$FFS_TMP/gpu-source-policy.sh" ]
(
    . "$FFS_TMP/gpu-source-policy.sh"
    for policy in descending ascending maintenance-vote; do
        case "$policy" in
            ascending) frequencies='19200000 200000000 307200000'; maintenance_bus=0 ;;
            maintenance-vote) frequencies='307200000 200000000 19200000'; maintenance_bus=1 ;;
            descending) frequencies='307200000 200000000 19200000'; maintenance_bus=0 ;;
        esac
        level_index=0
        for frequency in $frequencies; do
            bus=1
            [ "$level_index" -ne 2 ] || bus=$maintenance_bus
            printf 'qcom,gpu-pwrlevel@%s {\n reg = <%s>;\n qcom,gpu-freq = <%s>;\n qcom,bus-freq = <%s>;\n qcom,bus-min = <%s>;\n qcom,bus-max = <%s>;\n};\n' \
                "$level_index" "$level_index" "$frequency" "$bus" "$bus" "$bus"
            level_index=$((level_index + 1))
        done > "$FFS_TMP/gpu-$policy.dtsi"
        if [ "$policy" = descending ]; then
            check_gpu_power_levels "$FFS_TMP/gpu-$policy.dtsi"
        elif check_gpu_power_levels "$FFS_TMP/gpu-$policy.dtsi" 2>/dev/null; then
            echo "GPU source policy accepted $policy" >&2
            exit 1
        fi
    done
)

echo "kernel candidate source policy tests: ok"
