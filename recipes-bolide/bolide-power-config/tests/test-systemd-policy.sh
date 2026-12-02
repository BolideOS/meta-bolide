#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
LAYER_ROOT=$(cd "$BASE/../.." && pwd)
POWERD_UNIT="$LAYER_ROOT/../bolide-powerd/data/bolide-powerd.service"
POWERD_DROPIN="$BASE/bolide-power-config/powerd-deps.conf"
LIFECYCLE_UNIT="$LAYER_ROOT/recipes-bolide/bolide-user-lifecycle/bolide-user-lifecycle/bolide-user-lifecycle-init.service"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-systemd-policy.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

mkdir -p \
    "$TMP/usr/lib/systemd/system/bolide-powerd.service.d" \
    "$TMP/etc/systemd/system"
cp "$POWERD_UNIT" "$TMP/usr/lib/systemd/system/bolide-powerd.service"
cp "$POWERD_DROPIN" \
    "$TMP/usr/lib/systemd/system/bolide-powerd.service.d/10-no-boot-radio.conf"
cp "$LIFECYCLE_UNIT" \
    "$TMP/usr/lib/systemd/system/bolide-user-lifecycle-init.service"

merged_powerd=$(systemd-analyze --root="$TMP" cat-config \
    systemd/system/bolide-powerd.service)
printf '%s\n' "$merged_powerd" | grep -Fxq 'Wants=mce.service'
printf '%s\n' "$merged_powerd" |
    grep -Fxq 'After=dbus.service mce.service bolide-user-lifecycle-init.service'
if printf '%s\n' "$merged_powerd" | grep -Fxq 'Wants='; then
    echo "merged powerd unit resets required Wants" >&2
    exit 1
fi

merged_lifecycle=$(systemd-analyze --root="$TMP" cat-config \
    systemd/system/bolide-user-lifecycle-init.service)
printf '%s\n' "$merged_lifecycle" | grep -Fxq 'Wants=mce.service'
printf '%s\n' "$merged_lifecycle" | grep -Eq '^After=.*mce.service'
if printf '%s\n' "$merged_lifecycle" | grep -Eq '^Before=.*mce.service'; then
    echo "lifecycle init runs before MCE is available" >&2
    exit 1
fi

echo "offline systemd dependency merge tests: ok"
