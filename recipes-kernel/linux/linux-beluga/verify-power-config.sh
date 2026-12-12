#!/bin/sh
#
# Validate the conservative Beluga kernel policy in a resolved .config.
# The same checker accepts power-optimize.cfg for a direct static smoke test:
#   sh verify-power-config.sh power-optimize.cfg

config_file=${1:-}
qualify=0
[ "${2:-}" = "--qualify-ffs-suspend" ] && qualify=1

if [ -z "$config_file" ] || [ ! -r "$config_file" ]; then
    echo "Usage: $0 KCONFIG_FILE" >&2
    exit 2
fi

awk -v qualify="$qualify" '
function expect(symbol, value) {
    expected_count++
    expected_symbol[expected_count] = symbol
    expected_value[expected_count] = value
}

BEGIN {
    expect("CONFIG_CPU_FREQ_DEFAULT_GOV_PERFORMANCE", "n")
    expect("CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL", "y")
    expect("CONFIG_CPU_FREQ_GOV_PERFORMANCE", "y")
    expect("CONFIG_CPU_FREQ_GOV_SCHEDUTIL", "y")

    expect("CONFIG_NO_HZ_IDLE", "y")
    expect("CONFIG_HIGH_RES_TIMERS", "y")
    expect("CONFIG_HZ_100", "y")
    expect("CONFIG_RCU_FAST_NO_HZ", "y")
    expect("CONFIG_CPU_IDLE", "y")
    expect("CONFIG_CPU_IDLE_GOV_MENU", "y")
    expect("CONFIG_SUSPEND", "y")
    expect("CONFIG_SUSPEND_SKIP_SYNC", "n")
    expect("CONFIG_PM_SLEEP", "y")
    expect("CONFIG_PM_AUTOSLEEP", "y")
    expect("CONFIG_PM_WAKELOCKS", "y")
    expect("CONFIG_PM_WAKELOCKS_GC", "y")
    expect("CONFIG_PM_OPP", "y")
    expect("CONFIG_PM_CLK", "y")
    expect("CONFIG_MSM_PM_LEGACY", "y")

    expect("CONFIG_QCOM_WATCHDOG_V2", "y")
    expect("CONFIG_WQ_WATCHDOG", "y")

    expect("CONFIG_SPMI_MSM_PMIC_ARB", "y")
    expect("CONFIG_QPNP_FG_GEN3", "y")
    expect("CONFIG_QPNP_SMB2", "y")
    expect("CONFIG_REGULATOR_FIXED_VOLTAGE", "y")
    expect("CONFIG_REGULATOR_QCOM_RPM", "y")
    expect("CONFIG_REGULATOR_QCOM_SPMI", "y")
    expect("CONFIG_REGULATOR_RPM_SMD", "y")
    expect("CONFIG_REGULATOR_CPR", "y")
    expect("CONFIG_REGULATOR_FAN49103", "y")

    expect("CONFIG_KEYBOARD_GPIO", "y")
    expect("CONFIG_TOUCHSCREEN_CYPRESS_CYTTSP5", "y")
    expect("CONFIG_AW8624_HAPTIC", "y")
    expect("CONFIG_USB_F_SERIAL", "y")
    expect("CONFIG_USB_F_MASS_STORAGE", "y")
    expect("CONFIG_USB_CONFIGFS_SERIAL", "y")
    expect("CONFIG_USB_CONFIGFS_MASS_STORAGE", "y")
    expect("CONFIG_BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND", "y")
    expect("CONFIG_BOLIDE_BELUGA_WCNSS_PIL_CONTROL", "y")

    expect("CONFIG_MMC_BLOCK", "y")
    expect("CONFIG_MMC_CLKGATE", "y")
    expect("CONFIG_MMC_BLOCK_DEFERRED_RESUME", "y")
}

/^CONFIG_[A-Za-z0-9_]+=/ {
    equals = index($0, "=")
    actual[substr($0, 1, equals - 1)] = substr($0, equals + 1)
    next
}

/^# CONFIG_[A-Za-z0-9_]+ is not set$/ {
    split($0, fields, " ")
    actual[fields[2]] = "n"
    next
}

END {
    failed = 0

    # Default-off candidate: production must not have it; a deliberate
    # qualification build (--qualify-ffs-suspend) must have it.
    ffs = actual["CONFIG_BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND"]
    if (qualify && ffs != "y") {
        print "qualification build requires CONFIG_BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND=y" > "/dev/stderr"
        failed = 1
    } else if (!qualify && ffs == "y") {
        print "CONFIG_BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND must stay off" > "/dev/stderr"
        failed = 1
    }

    for (i = 1; i <= expected_count; i++) {
        symbol = expected_symbol[i]
        wanted = expected_value[i]
        if (!(symbol in actual)) {
            printf "Missing %s (expected %s)\n", symbol, wanted > "/dev/stderr"
            failed = 1
        } else if (actual[symbol] != wanted) {
            printf "%s=%s (expected %s)\n", symbol, actual[symbol], wanted > "/dev/stderr"
            failed = 1
        }
    }

    if (!failed) {
        printf "Validated %d Beluga kernel config invariants in %s\n",
            expected_count, FILENAME
    }

    exit failed
}
' "$config_file"
