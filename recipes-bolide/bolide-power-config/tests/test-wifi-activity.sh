#!/bin/sh
# Behaviour tests for bolide-wifi-activity with a fake connmanctl and a fake
# systemctl: no radio, no connman.

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$BASE/bolide-power-config/bolide-wifi-activity.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-wifi-activity.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

fail()
{
    echo "FAIL: $*" >&2
    exit 1
}

cat >"$TMP/systemctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/systemctl.log"
[ "$1 $2 $3" = "is-active --quiet connman.service" ] || exit 3
[ -e "$FAKE_DIR/service-down" ] && exit 3
exit 0
EOF
cat >"$TMP/connmanctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/connmanctl.log"
[ -e "$FAKE_DIR/ctl-fails" ] && exit 1
case "$1" in
services) cat "$FAKE_DIR/services" ;;
technologies) cat "$FAKE_DIR/technologies" ;;
*) exit 1 ;;
esac
EOF
chmod +x "$TMP/systemctl" "$TMP/connmanctl"

export FAKE_DIR="$TMP/state"
export BOLIDE_CONNMANCTL_BIN="$TMP/connmanctl"
export BOLIDE_SYSTEMCTL_BIN="$TMP/systemctl"

technologies()
{
    # technologies <wifi tethering True|False>
    cat >"$FAKE_DIR/technologies" <<EOT
/net/connman/technology/bluetooth
  Name = Bluetooth
  Type = bluetooth
  Powered = True
  Connected = False
  Tethering = False
/net/connman/technology/wifi
  Name = WiFi
  Type = wifi
  Powered = True
  Connected = False
  Tethering = $1
EOT
}

reset()
{
    rm -rf "$FAKE_DIR"
    mkdir -p "$FAKE_DIR"
    : >"$FAKE_DIR/systemctl.log"
    : >"$FAKE_DIR/connmanctl.log"
    : >"$FAKE_DIR/services"
    technologies False
}

# check <expected exit> <description>
check()
{
    rc=0
    sh "$SCRIPT" || rc=$?
    [ "$rc" -eq "$1" ] || fail "$2: exit $rc, expected $1"
}

reset
check 1 "powered, no service, not tethering"

for state in O R a c d; do
    reset
    printf '*A%s Home Net            wifi_aabbcc_686f6d65_managed_psk\n' \
        "$state" >"$FAKE_DIR/services"
    check 0 "a Wi-Fi service in state $state"
done

reset
printf '*A  Home Net            wifi_aabbcc_686f6d65_managed_psk\n' \
    >"$FAKE_DIR/services"
check 1 "a known but disconnected network is idle"

reset
printf '   Cafe                 wifi_aabbcc_63616665_managed_none\n' \
    >"$FAKE_DIR/services"
check 1 "a merely visible network is idle"

reset
printf '*AO Pair                bluetooth_C8_24_78_B6_4D_20\n' \
    >"$FAKE_DIR/services"
check 1 "another technology's connected service is not Wi-Fi use"

reset
technologies True
check 0 "tethering counts as in use"

reset
cat >"$FAKE_DIR/technologies" <<'EOT'
/net/connman/technology/bluetooth
  Name = Bluetooth
  Type = bluetooth
  Powered = True
  Connected = False
  Tethering = True
/net/connman/technology/wifi
  Name = WiFi
  Type = wifi
  Powered = True
  Connected = False
  Tethering = False
EOT
check 1 "another technology tethering is not Wi-Fi use"

reset
touch "$FAKE_DIR/service-down"
printf '*AO Home Net            wifi_aabbcc_686f6d65_managed_psk\n' \
    >"$FAKE_DIR/services"
check 1 "a stopped connman is idle and connmanctl is never asked"
[ ! -s "$FAKE_DIR/connmanctl.log" ] || fail "must not query connmanctl when the service is down"

reset
touch "$FAKE_DIR/ctl-fails"
check 2 "connmanctl failing means cannot tell"

reset
: >"$FAKE_DIR/technologies"
check 2 "no Wi-Fi technology listed means cannot tell"

echo "PASS: bolide-wifi-activity"
