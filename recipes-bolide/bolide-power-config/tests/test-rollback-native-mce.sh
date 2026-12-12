#!/bin/sh

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
ROLLBACK="$BASE/bolide-power-config/rollback-native-mce.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-native-rollback.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

mkdir -p "$TMP/usr/lib/systemd/system/bolide-powerd.service.d"
: > "$TMP/mce.mask"
: > "$TMP/usr/lib/systemd/system/bolide-powerd.service.d/10-no-boot-radio.conf"

cat > "$TMP/id" <<'EOF'
#!/bin/sh
echo "${TEST_UID:-0}"
EOF
cat > "$TMP/systemctl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$TEST_ROOT/systemctl.log"
if [ "$1" = is-active ]; then
    [ "${TEST_SERVICES_READY:-1}" -eq 1 ]
fi
EOF
chmod +x "$TMP/id" "$TMP/systemctl"

export TEST_ROOT="$TMP"
export BOLIDE_ID_BIN="$TMP/id"
export BOLIDE_SYSTEMCTL_BIN="$TMP/systemctl"
export BOLIDE_MCE_MASK_FILE="$TMP/mce.mask"
export BOLIDE_NATIVE_POWERD_DROPIN="$TMP/usr/lib/systemd/system/bolide-powerd.service.d/10-no-boot-radio.conf"
export BOLIDE_LEGACY_POWERD_DROPIN_DIR="$TMP/etc/systemd/system/bolide-powerd.service.d"
export BOLIDE_MCE_BOOT_LINK="$TMP/etc/systemd/system/multi-user.target.wants/mce.service"
export BOLIDE_ROLLBACK_WAIT_SECONDS=1

TEST_SERVICES_READY=1 sh "$ROLLBACK"
[ ! -e "$BOLIDE_MCE_MASK_FILE" ]
[ ! -e "$BOLIDE_NATIVE_POWERD_DROPIN" ]
grep -Fxq 'Wants=mce.service' \
    "$BOLIDE_LEGACY_POWERD_DROPIN_DIR/10-mce-rollback.conf"
grep -Fxq 'After=mce.service' \
    "$BOLIDE_LEGACY_POWERD_DROPIN_DIR/10-mce-rollback.conf"
[ "$(readlink "$BOLIDE_MCE_BOOT_LINK")" = \
    /usr/lib/systemd/system/mce.service ]
stop_powerd=$(
    grep -n '^stop bolide-powerd.service$' "$TMP/systemctl.log" |
        head -1 | cut -d: -f1
)
start_mce=$(
    grep -n '^start mce.service$' "$TMP/systemctl.log" |
        head -1 | cut -d: -f1
)
start_powerd=$(
    grep -n '^start bolide-powerd.service$' "$TMP/systemctl.log" |
        head -1 | cut -d: -f1
)
restart_shell=$(
    grep -n '^--machine=ceres@.host --user restart bolide-shell.service$' \
        "$TMP/systemctl.log" | head -1 | cut -d: -f1
)
[ "$stop_powerd" -lt "$start_mce" ]
[ "$start_mce" -lt "$start_powerd" ]
[ "$start_powerd" -lt "$restart_shell" ]

TEST_UID=1000 sh "$ROLLBACK" >/dev/null 2>&1 && exit 1

echo "native MCE rollback branch tests: ok"
