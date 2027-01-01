#!/bin/sh
# Is the Bluetooth radio in use? Asked by powerd's Bluetooth idle shutdown
# while the user's Bluetooth request is on.
#
#   exit 0  a device is connected, or discovery is running
#   exit 1  bluetooth.service is not running, or nothing is connected and
#           nothing is discovering
#   exit 2  cannot tell (bluetoothctl failed or timed out): powerd switches the
#           radio off on this only after several in a row
#
# The arguments are addresses whose connection does not count: the phones the
# watch syncs with.
#
# It never starts BlueZ: bluetoothctl against a stopped service would not,
# but the unit state is the cheap, certain liveness check.

set -u

BLUETOOTHCTL=${BOLIDE_BLUETOOTHCTL_BIN:-bluetoothctl}
SYSTEMCTL=${BOLIDE_SYSTEMCTL_BIN:-systemctl}
TIMEOUT=${BOLIDE_BLUETOOTH_ACTIVITY_TIMEOUT_SECONDS:-3}

"$SYSTEMCTL" is-active --quiet bluetooth.service 2>/dev/null || exit 1

# A hung bluetoothd must not hang the idle watch: bound every query.
query()
{
    if command -v timeout >/dev/null 2>&1; then
        timeout "$TIMEOUT" "$BLUETOOTHCTL" "$@"
    else
        "$BLUETOOTHCTL" "$@"
    fi
}

connected=$(query devices Connected 2>/dev/null) || exit 2
others=$(printf '%s\n' "$connected" | while read -r kind address _; do
    [ "$kind" = Device ] || continue
    case " $* " in
    *" $address "*) ;;
    *) echo "$address" ;;
    esac
done)
[ -n "$others" ] && exit 0

show=$(query show 2>/dev/null) || exit 2
# No adapter at all prints no "Controller" line; that is not "idle".
printf '%s\n' "$show" | grep -q '^Controller ' || exit 2
printf '%s\n' "$show" | grep -q '^[[:space:]]*Discovering: yes' && exit 0
exit 1
