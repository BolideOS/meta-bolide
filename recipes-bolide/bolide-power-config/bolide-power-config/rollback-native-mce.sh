#!/bin/sh

set -eu

PATH=/usr/bin:/usr/sbin:/bin:/sbin
ID_BIN=${BOLIDE_ID_BIN:-id}
SYSTEMCTL_BIN=${BOLIDE_SYSTEMCTL_BIN:-systemctl}
MCE_MASK=${BOLIDE_MCE_MASK_FILE:-/etc/systemd/system/mce.service}
NATIVE_DROPIN=${BOLIDE_NATIVE_POWERD_DROPIN:-/usr/lib/systemd/system/bolide-powerd.service.d/10-no-boot-radio.conf}
LEGACY_DROPIN_DIR=${BOLIDE_LEGACY_POWERD_DROPIN_DIR:-/etc/systemd/system/bolide-powerd.service.d}
MCE_BOOT_LINK=${BOLIDE_MCE_BOOT_LINK:-/etc/systemd/system/multi-user.target.wants/mce.service}
WAIT_SECONDS=${BOLIDE_ROLLBACK_WAIT_SECONDS:-30}

if [ "$("$ID_BIN" -u)" -ne 0 ]; then
    echo "native MCE rollback requires root" >&2
    exit 1
fi

rm -f "$MCE_MASK" "$NATIVE_DROPIN"
mkdir -p "$LEGACY_DROPIN_DIR"
cat > "$LEGACY_DROPIN_DIR/10-mce-rollback.conf" <<'EOF'
[Unit]
Wants=mce.service
After=mce.service
EOF
mkdir -p "$(dirname "$MCE_BOOT_LINK")"
ln -sf /usr/lib/systemd/system/mce.service "$MCE_BOOT_LINK"

"$SYSTEMCTL_BIN" daemon-reload
"$SYSTEMCTL_BIN" stop suspend-helper.service
"$SYSTEMCTL_BIN" stop bolide-powerd.service
"$SYSTEMCTL_BIN" start mce.service
"$SYSTEMCTL_BIN" start bolide-powerd.service
"$SYSTEMCTL_BIN" --machine=ceres@.host --user restart bolide-shell.service

remaining=$WAIT_SECONDS
ready=0
while [ "$remaining" -gt 0 ]; do
    if "$SYSTEMCTL_BIN" is-active --quiet mce.service &&
       "$SYSTEMCTL_BIN" is-active --quiet bolide-powerd.service &&
       "$SYSTEMCTL_BIN" --machine=ceres@.host --user \
           is-active --quiet bolide-shell.service; then
        ready=1
        break
    fi
    sleep 1
    remaining=$((remaining - 1))
done

if [ "$ready" -ne 1 ]; then
    echo "MCE rollback did not converge" >&2
    exit 1
fi

"$SYSTEMCTL_BIN" start suspend-helper.service
if ! "$SYSTEMCTL_BIN" is-active --quiet suspend-helper.service; then
    echo "MCE rollback restored owners but suspend initialization failed" >&2
    exit 1
fi
echo "MCE rollback active"
