#!/bin/sh
# Gives the watch one Bluetooth address for good. Run by bolide-subsystemctl
# before the Bluetooth HAL starts.
#
# The HAL reads the address from a file on /persist. When that is missing it
# makes up a random one and keeps it in /data, which a reflash wipes: every
# reflash then changed the address and broke the pairings. This writes the
# file once, and /persist survives a reflash.
#
# The address is, in this order: the one in the file, the one in use now (so
# the pairings stay), or a locally administered one from the serial number.

set -u

PATH=/usr/bin:/usr/sbin:/bin:/sbin:/system/bin
ADDRESS_FILE=${BOLIDE_BT_ADDRESS_FILE:-/persist/bdaddr.txt}
CMDLINE_FILE=${BOLIDE_CMDLINE_FILE:-/proc/cmdline}
GETPROP=${BOLIDE_GETPROP_BIN:-getprop}
SETPROP=${BOLIDE_SETPROP_BIN:-setprop}
PROPERTY=persist.vendor.service.bdroid.bdaddr

# Six hex pairs; not all zero, and not a group address (an odd first byte,
# which covers all ones).
valid()
{
    printf '%s\n' "$1" |
        grep -Eqi '^[0-9a-f][02468ace](:[0-9a-f]{2}){5}$' &&
        [ "$1" != 00:00:00:00:00:00 ]
}

from_serial()
{
    serial=$(tr ' ' '\n' < "$CMDLINE_FILE" |
        sed -n 's/^androidboot\.serialno=//p' | head -n 1)
    [ -n "$serial" ] || return 1
    # 02 as the first byte says the address is locally administered.
    printf 'bolideos-bluetooth:%s' "$serial" | sha256sum |
        sed 's/^\(..\)\(..\)\(..\)\(..\)\(..\).*/02:\1:\2:\3:\4:\5/' |
        tr 'a-f' 'A-F'
}

# Written in one step, without a line end, and readable by the HAL's user.
save()
{
    tmp="$ADDRESS_FILE.new"
    printf '%s' "$1" > "$tmp" && chmod 0644 "$tmp" && sync "$tmp" &&
        mv "$tmp" "$ADDRESS_FILE"
}

in_use=$("$GETPROP" "$PROPERTY" 2>/dev/null)
address=$(head -n 1 "$ADDRESS_FILE" 2>/dev/null | cut -c 1-17)
if ! valid "$address"; then
    address=$in_use
    valid "$address" || address=$(from_serial)
    valid "$address" || exit 1
    save "$address" || echo "cannot write $ADDRESS_FILE" >&2
fi
[ "$address" = "$in_use" ] || "$SETPROP" "$PROPERTY" "$address"
