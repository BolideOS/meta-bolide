#!/bin/sh
# Behaviour tests for bolide-bt-address with fake Android properties.

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$BASE/bolide-power-config/bolide-bt-address.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-bt-address.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

export FAKE_PROPERTY="$TMP/property"
export BOLIDE_BT_ADDRESS_FILE="$TMP/persist/bdaddr.txt"
export BOLIDE_CMDLINE_FILE="$TMP/cmdline"
export BOLIDE_GETPROP_BIN="$TMP/getprop"
export BOLIDE_SETPROP_BIN="$TMP/setprop"

cat > "$TMP/getprop" <<'EOF'
#!/bin/sh
[ "$1" = persist.vendor.service.bdroid.bdaddr ] || exit 1
cat "$FAKE_PROPERTY" 2>/dev/null
EOF
cat > "$TMP/setprop" <<'EOF'
#!/bin/sh
[ "$1" = persist.vendor.service.bdroid.bdaddr ] || exit 1
printf '%s\n' "$2" > "$FAKE_PROPERTY"
EOF
chmod +x "$TMP/getprop" "$TMP/setprop"

fail()
{
    echo "FAIL: $*" >&2
    exit 1
}

reset()
{
    rm -rf "$TMP/persist" "$FAKE_PROPERTY"
    mkdir "$TMP/persist"
    echo 'console=null androidboot.serialno=C7X0001 quiet' > "$TMP/cmdline"
}

# expect <address> <description>: both places must hold it
expect()
{
    [ "$(cat "$BOLIDE_BT_ADDRESS_FILE")" = "$1" ] || fail "$2: file"
    [ "$(cat "$FAKE_PROPERTY")" = "$1" ] || fail "$2: property"
}

# Nothing known: from the serial number, the same one every time.
reset
sh "$SCRIPT"
derived=$(cat "$BOLIDE_BT_ADDRESS_FILE")
printf '%s\n' "$derived" | grep -Eq '^02(:[0-9A-F]{2}){5}$' ||
    fail "derived address: $derived"
[ "$(wc -c < "$BOLIDE_BT_ADDRESS_FILE")" -eq 17 ] || fail "file length"
[ "$(stat -c %a "$BOLIDE_BT_ADDRESS_FILE")" = 644 ] || fail "file mode"
expect "$derived" "derived"
reset
sh "$SCRIPT"
expect "$derived" "derived again"
reset
echo 'androidboot.serialno=C7X0002' > "$TMP/cmdline"
sh "$SCRIPT"
[ "$(cat "$BOLIDE_BT_ADDRESS_FILE")" != "$derived" ] ||
    fail "two watches share an address"

# The address in use is kept, so the pairings are too.
reset
echo 22:22:AB:CD:EF:01 > "$FAKE_PROPERTY"
sh "$SCRIPT"
expect 22:22:AB:CD:EF:01 "in use"

# After a reflash /data is empty and the file decides; also when the HAL
# has made up another one since.
rm "$FAKE_PROPERTY"
sh "$SCRIPT"
expect 22:22:AB:CD:EF:01 "after a reflash"
echo 22:22:99:99:99:99 > "$FAKE_PROPERTY"
sh "$SCRIPT"
expect 22:22:AB:CD:EF:01 "file over property"

# A factory file with a line end is left as it is.
reset
echo 00:1a:7d:da:71:13 > "$BOLIDE_BT_ADDRESS_FILE"
sh "$SCRIPT"
expect 00:1a:7d:da:71:13 "factory file"
[ "$(wc -c < "$BOLIDE_BT_ADDRESS_FILE")" -eq 18 ] || fail "file rewritten"

# Useless addresses are replaced.
for bad in 00:00:00:00:00:00 FF:FF:FF:FF:FF:FF 01:02:03:04:05:06 garbage; do
    reset
    printf '%s' "$bad" > "$BOLIDE_BT_ADDRESS_FILE"
    echo "$bad" > "$FAKE_PROPERTY"
    sh "$SCRIPT"
    expect "$derived" "bad address $bad"
done

# Without /persist the derived address still works, through the property.
reset
rmdir "$TMP/persist"
sh "$SCRIPT" 2>/dev/null
[ "$(cat "$FAKE_PROPERTY")" = "$derived" ] || fail "no /persist"

# Nothing to go by: says so and changes nothing.
reset
echo 'quiet' > "$TMP/cmdline"
if sh "$SCRIPT"; then fail "no serial number must fail"; fi
[ ! -e "$BOLIDE_BT_ADDRESS_FILE" ] || fail "file without an address"

echo "PASS: bolide-bt-address"
