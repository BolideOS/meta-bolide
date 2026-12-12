#!/bin/sh
# BolideOS Power Optimization — runs at boot (before bolide-powerd)
# Sets up low-level kernel tunables that powerd cannot control.
# CPU governor, CPU cores, and audio modules are managed by bolide-powerd
# via power profiles — do NOT set them here.

# --- Set minimum CPU frequency when idle ---
# Force lowest freq as floor — governor will scale up as needed
for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_min_freq; do
    cat "$(dirname "$f")/cpuinfo_min_freq" > "$f" 2>/dev/null
done

# --- Enable kernel autosleep ---
# [DISABLED]: This forces the watch into deep sleep before the UI can even load, 
# breaking hardware buttons and causing a permanent black screen.
# if [ -f /sys/power/autosleep ]; then
#     echo mem > /sys/power/autosleep
# fi


# --- Console suspend (don't wake for printk) ---
if [ -f /sys/module/printk/parameters/console_suspend ]; then
    echo 1 > /sys/module/printk/parameters/console_suspend
fi

# --- Reduce kernel log level (fewer wakeups from printk) ---
echo 4 > /proc/sys/kernel/printk 2>/dev/null

# --- Enable LPM deep sleep at runtime ---
# (safety net in case kernel cmdline still has sleep_disabled=1)
if [ -f /sys/module/lpm_levels/parameters/sleep_disabled ]; then
    echo N > /sys/module/lpm_levels/parameters/sleep_disabled
fi
if [ -f /sys/module/lpm_levels_legacy/parameters/sleep_disabled ]; then
    echo N > /sys/module/lpm_levels_legacy/parameters/sleep_disabled
fi

# --- IO Scheduler: noop for flash storage ---
# cfq wastes CPU on seek optimization that flash doesn't need
for q in /sys/block/mmcblk*/queue/scheduler; do
    echo noop > "$q" 2>/dev/null
done

# --- Reduce IO readahead (flash has no seek penalty) ---
for q in /sys/block/mmcblk*/queue/read_ahead_kb; do
    echo 64 > "$q" 2>/dev/null
done

# --- Disable IO stats collection (fewer timer interrupts) ---
for q in /sys/block/mmcblk*/queue/iostats; do
    echo 0 > "$q" 2>/dev/null
done

# --- Disable add_random entropy from block devices ---
for q in /sys/block/mmcblk*/queue/add_random; do
    echo 0 > "$q" 2>/dev/null
done

# --- VM tuning: reduce dirty page writeback frequency ---
echo 30 > /proc/sys/vm/dirty_ratio 2>/dev/null
echo 10 > /proc/sys/vm/dirty_background_ratio 2>/dev/null
echo 6000 > /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null
echo 6000 > /proc/sys/vm/dirty_expire_centisecs 2>/dev/null
echo 50 > /proc/sys/vm/vfs_cache_pressure 2>/dev/null
echo 0 > /proc/sys/vm/page-cluster 2>/dev/null
echo 1 > /proc/sys/vm/laptop_mode 2>/dev/null

# --- Disable kernel watchdog (saves timer wakeups) ---
echo 0 > /proc/sys/kernel/watchdog 2>/dev/null
echo 0 > /proc/sys/kernel/nmi_watchdog 2>/dev/null
# Disable hung task detector (another source of timer wakeups)
echo 0 > /proc/sys/kernel/hung_task_timeout_secs 2>/dev/null

# --- Reduce scheduler wakeups ---
echo 1 > /proc/sys/kernel/sched_child_runs_first 2>/dev/null
# Increase scheduler migration cost to reduce cross-CPU wakeups
echo 5000000 > /proc/sys/kernel/sched_migration_cost_ns 2>/dev/null

# --- Reduce stat collection overhead ---
echo 0 > /proc/sys/kernel/sched_schedstats 2>/dev/null

# --- Timer slack: allow kernel to coalesce timer wakeups ---
# Default 50us is too aggressive; 100ms lets timers batch
echo 100000 > /proc/sys/kernel/timer_migration 2>/dev/null

# --- WiFi power save ---
if [ -d /sys/class/net/wlan0 ]; then
    iw dev wlan0 set power_save on 2>/dev/null
fi

# --- Bluetooth power management ---
for f in /sys/class/bluetooth/hci*/idle_timeout; do
    echo 3000 > "$f" 2>/dev/null
done

# Modem PIL ownership is demand-controlled by bolide-hardware@modem.service.
# This boot helper must not race that transaction with a direct shutdown write.

# --- USB autosuspend ---
# [DISABLED]: This forcibly unbinds ADB and kills USB connectivity
# immediately on boot!
# for f in /sys/bus/usb/devices/*/power/autosuspend; do
#     echo 1 > "$f" 2>/dev/null
# done
# for f in /sys/bus/usb/devices/*/power/control; do
#     echo auto > "$f" 2>/dev/null
# done

# --- PCI/bus power management ---
# [DISABLED]: Blindly putting all platform devices on "auto" suspends the
# touchscreen controller, display controller, and hardware buttons!
# for f in /sys/bus/platform/devices/*/power/control; do
#     echo auto > "$f" 2>/dev/null
# done

# --- Disable kernel tracing ---
if [ -f /sys/kernel/debug/tracing/tracing_on ]; then
    echo 0 > /sys/kernel/debug/tracing/tracing_on 2>/dev/null
fi
# Disable all trace events
if [ -d /sys/kernel/debug/tracing/events ]; then
    echo 0 > /sys/kernel/debug/tracing/events/enable 2>/dev/null
fi

# --- Remount with noatime to reduce write IO ---
mount -o remount,noatime,nodiratime / 2>/dev/null
mount -o remount,noatime,nodiratime /persist 2>/dev/null
mount -o remount,noatime,nodiratime /vendor 2>/dev/null

# --- Disable core dumps (save flash writes) ---
echo 0 > /proc/sys/kernel/core_pattern 2>/dev/null
ulimit -c 0 2>/dev/null

# --- Reduce inotify limits (fewer watcher wakeups) ---
echo 128 > /proc/sys/fs/inotify/max_user_watches 2>/dev/null
echo 64 > /proc/sys/fs/inotify/max_user_instances 2>/dev/null

# KGSL uses default_pwrlevel on wake, not for idle. Discover the maximum
# operating rate so wake stays fast with either the old or corrected table.
configure_gpu_wake_level()
{
    gpu_dir=$1
    levels=$(cat "$gpu_dir/num_pwrlevels") || return 1
    case "$levels" in
        ''|*[!0-9]*)
            echo "GPU wake policy: invalid power-level count" >&2
            return 1
            ;;
    esac
    if ! level=$(awk -v expected="$levels" '
        BEGIN { count = 0; maximum = 0; selected = -1 }
        {
            for (i = 1; i <= NF; i++) {
                if ($i !~ /^[0-9]+$/ || $i <= 0)
                    invalid = 1
                if ($i > maximum) {
                    maximum = $i
                    selected = count
                }
                count++
            }
        }
        END {
            if (invalid || count == 0 || count != expected)
                exit 1
            print selected
        }
    ' "$gpu_dir/freq_table_mhz"); then
        echo "GPU wake policy: invalid or unavailable frequency table" >&2
        return 1
    fi
    if ! printf '%s\n' "$level" > "$gpu_dir/default_pwrlevel"; then
        echo "GPU wake policy: cannot set wake level $level" >&2
        return 1
    fi
    applied=$(cat "$gpu_dir/default_pwrlevel") || return 1
    if [ "$applied" != "$level" ]; then
        echo "GPU wake policy: requested $level, read back $applied" >&2
        return 1
    fi
}

# Enable GPU NAP and power collapse
for f in /sys/class/kgsl/kgsl-3d0/force_no_nap; do
    echo 0 > "$f" 2>/dev/null
done
for f in /sys/class/kgsl/kgsl-3d0/force_rail_on; do
    echo 0 > "$f" 2>/dev/null
done
for f in /sys/class/kgsl/kgsl-3d0/force_clk_on; do
    echo 0 > "$f" 2>/dev/null
done
for f in /sys/class/kgsl/kgsl-3d0/force_bus_on; do
    echo 0 > "$f" 2>/dev/null
done
for f in /sys/class/kgsl/kgsl-3d0/idle_timer; do
    echo 64 > "$f" 2>/dev/null
done

# --- DEVFREQ: set memory/bus to powersave ---
for f in /sys/class/devfreq/*/governor; do
    echo "powersave" > "$f" 2>/dev/null
done

if [ -d /sys/class/kgsl/kgsl-3d0 ]; then
    configure_gpu_wake_level /sys/class/kgsl/kgsl-3d0 || exit 1
fi

# --- Reduce systemd runtime journal size ---
journalctl --vacuum-size=8M 2>/dev/null
