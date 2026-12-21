#!/bin/sh
# Behaviour tests for bolide-audio-lease and bolide-alarm-tone with a fake
# busctl and pactl: no device, no D-Bus.

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
FILES="$BASE/bolide-power-config"
LEASE_SH="$FILES/bolide-audio-lease.sh"
TONE_SH="$FILES/bolide-alarm-tone.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-alarm-tone.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

fail()
{
    echo "FAIL: $*" >&2
    exit 1
}

# busctl prints the JSON reply as an escaped D-Bus string.
cat >"$TMP/busctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/busctl.log"
case "$*" in
*AcquireDetachedAudioLease* | *AcquireAudioLease*)
    [ -e "$FAKE_DIR/lease-refused" ] && { echo 's "{\"ok\":false,\"reason\":\"busy\"}"'; exit 0; }
    echo 's "{\"ok\":true,\"leaseId\":\"lease-7\",\"ttlMs\":60000,\"state\":\"starting\"}"'
    ;;
*RenewAudioLease*) echo 's "{\"ok\":true}"' ;;
*ReleaseAudioLease*)
    [ -e "$FAKE_DIR/release-unknown" ] && { echo 's "{\"ok\":false,\"reason\":\"unknown-lease\"}"'; exit 0; }
    echo 's "{\"ok\":true}"'
    ;;
*GetAudioLeaseState*) echo 's "{\"active\":true}"' ;;
*) exit 1 ;;
esac
EOF

cat >"$TMP/pactl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE_DIR/pactl.log"
case "$1" in
info) [ -e "$FAKE_DIR/audio-down" ] && exit 1; echo "Server String: x" ;;
get-sink-volume) echo "Volume: front-left: 19660 /  30% / -31.37 dB,   front-right: 19660 /  30% / -31.37 dB" ;;
get-sink-mute) echo "Mute: ${FAKE_MUTE:-no}" ;;
upload-sample) [ -e "$FAKE_DIR/upload-fails" ] && exit 1; exit 0 ;;
play-sample) exit 0 ;;
*) exit 0 ;;
esac
EOF
chmod +x "$TMP/busctl" "$TMP/pactl"
printf '#!/bin/sh\nexec sh "%s" "$@"\n' "$LEASE_SH" >"$TMP/lease"
chmod +x "$TMP/lease"

export FAKE_DIR="$TMP/state"
export BOLIDE_BUSCTL_BIN="$TMP/busctl"
export BOLIDE_PACTL_BIN="$TMP/pactl"
export BOLIDE_AUDIO_LEASE_BIN="$TMP/lease"
export BOLIDE_ALARM_TONE="$TMP/tone.wav"
export BOLIDE_ALARM_LOOP_SECONDS=0.05
: >"$BOLIDE_ALARM_TONE"

reset()
{
    rm -rf "$FAKE_DIR"
    mkdir -p "$FAKE_DIR"
    : >"$FAKE_DIR/busctl.log"
    : >"$FAKE_DIR/pactl.log"
    unset FAKE_MUTE
}

count()
{
    grep -c -- "$2" "$1" || true
}

# --- bolide-audio-lease ----------------------------------------------------
reset
id=$(sh "$LEASE_SH" acquire alarm 60000 detached) || fail "detached acquire failed"
[ "$id" = lease-7 ] || fail "lease id parsed as '$id'"
grep -q -- '--system .*call org.bolideos.powerd /org/bolideos/powerd org.bolideos.powerd.ProfileManager AcquireDetachedAudioLease si alarm 60000' \
    "$FAKE_DIR/busctl.log" || fail "detached acquire used the wrong call"

reset
sh "$LEASE_SH" acquire settings 30000 >/dev/null || fail "plain acquire failed"
grep -q ' AcquireAudioLease si settings 30000' "$FAKE_DIR/busctl.log" ||
    fail "plain acquire must use the caller-bound method"

reset
touch "$FAKE_DIR/lease-refused"
if sh "$LEASE_SH" acquire alarm 60000 detached >/dev/null; then
    fail "a refused lease must fail"
fi

reset
sh "$LEASE_SH" renew lease-7 60000 || fail "renew failed"
grep -q 'RenewAudioLease si lease-7 60000' "$FAKE_DIR/busctl.log" || fail "renew call"
sh "$LEASE_SH" release lease-7 || fail "release failed"
grep -q 'ReleaseAudioLease s lease-7' "$FAKE_DIR/busctl.log" || fail "release call"
touch "$FAKE_DIR/release-unknown"
if sh "$LEASE_SH" release lease-7; then fail "unknown lease release must fail"; fi
if sh "$LEASE_SH" bogus 2>/dev/null; then fail "unknown command must fail"; fi

# --- bolide-alarm-tone -----------------------------------------------------
reset
rc=0
timeout -s TERM 1 sh "$TONE_SH" || rc=$?
[ "$rc" -eq 0 ] || [ "$rc" -eq 124 ] || fail "tone exited $rc"
[ "$(count "$FAKE_DIR/pactl.log" '^play-sample bolide-alarm$')" -ge 2 ] ||
    fail "tone did not loop the sample"
grep -q 'upload-sample .*tone.wav bolide-alarm' "$FAKE_DIR/pactl.log" || fail "sample not uploaded"
grep -q 'remove-sample bolide-alarm' "$FAKE_DIR/pactl.log" || fail "sample not removed on stop"
grep -q 'AcquireDetachedAudioLease si alarm 60000' "$FAKE_DIR/busctl.log" ||
    fail "tone must take a detached lease"
grep -q 'ReleaseAudioLease s lease-7' "$FAKE_DIR/busctl.log" || fail "lease not released on stop"
# The alarm starts quiet, ignores the 30 % master volume as a floor, and
# restores the master afterwards.
grep -q 'set-sink-volume @DEFAULT_SINK@ 20%' "$FAKE_DIR/pactl.log" || fail "alarm did not start quiet"
grep -q 'set-sink-volume @DEFAULT_SINK@ 30%' "$FAKE_DIR/pactl.log" || fail "volume not restored"
if grep -q 'set-sink-volume @DEFAULT_SINK@ 70%' "$FAKE_DIR/pactl.log"; then fail "old 70 % floor still applied"; fi
first_volume=$(grep '^set-sink-volume' "$FAKE_DIR/pactl.log" | head -n 1)
[ "$first_volume" = 'set-sink-volume @DEFAULT_SINK@ 20%' ] || fail "first level was '$first_volume'"
last_volume=$(grep '^set-sink-volume' "$FAKE_DIR/pactl.log" | tail -n 1)
[ "$last_volume" = 'set-sink-volume @DEFAULT_SINK@ 30%' ] || fail "master volume must be restored last"

# The level ramps up to the cap and never above it, and the master is restored.
reset
BOLIDE_ALARM_START_VOLUME_PERCENT=20 BOLIDE_ALARM_MAX_VOLUME_PERCENT=50 \
    BOLIDE_ALARM_RAMP_SECONDS=2 BOLIDE_ALARM_LOOP_SECONDS=0.3 \
    timeout -s TERM 4 sh "$TONE_SH" || true
levels=$(grep '^set-sink-volume' "$FAKE_DIR/pactl.log" | sed 's/.* \([0-9]*\)%$/\1/')
grep -qx 50 <<EOF || fail "alarm never reached its cap: $levels"
$levels
EOF
alarm_levels=$(grep '^set-sink-volume' "$FAKE_DIR/pactl.log" | sed '$d' | sed 's/.* \([0-9]*\)%$/\1/')
mid=$(grep -vx '20\|50' <<EOF || true
$alarm_levels
EOF
)
[ -n "$mid" ] || fail "alarm jumped from start to cap without ramping: $alarm_levels"
[ "$(sort -n <<EOF | tail -n 1
$alarm_levels
EOF
)" -le 50 ] || fail "alarm exceeded the cap: $alarm_levels"

reset
FAKE_MUTE=yes timeout -s TERM 1 sh "$TONE_SH" || true
grep -q 'set-sink-mute @DEFAULT_SINK@ 0' "$FAKE_DIR/pactl.log" || fail "muted sink not unmuted"
grep -q 'set-sink-mute @DEFAULT_SINK@ yes' "$FAKE_DIR/pactl.log" || fail "mute not restored"

# The renew timer must run while the alarm keeps ringing.
reset
BOLIDE_ALARM_RENEW_SECONDS=2 BOLIDE_ALARM_LOOP_SECONDS=0.3 \
    timeout -s TERM 2 sh "$TONE_SH" || true
grep -q 'RenewAudioLease si lease-7 60000' "$FAKE_DIR/busctl.log" ||
    fail "lease not renewed while the alarm rings"

# The failsafe ends a tone nobody answered, restores the volume and releases
# the lease without needing a signal.
reset
rc=0
BOLIDE_ALARM_MAX_RING_SECONDS=1 BOLIDE_ALARM_LOOP_SECONDS=0.3 \
    timeout -s KILL 6 sh "$TONE_SH" || rc=$?
[ "$rc" -eq 0 ] || fail "failsafe did not stop the tone by itself (rc=$rc)"
grep -q 'ReleaseAudioLease s lease-7' "$FAKE_DIR/busctl.log" || fail "lease not released by the failsafe"
grep -q 'remove-sample bolide-alarm' "$FAKE_DIR/pactl.log" || fail "sample not removed by the failsafe"

# Failure paths stay silent, exit 0 and never keep a lease.
reset
touch "$FAKE_DIR/lease-refused"
sh "$TONE_SH" || fail "refused lease must not fail the unit"
[ "$(count "$FAKE_DIR/pactl.log" 'play-sample')" -eq 0 ] || fail "played without a lease"

reset
touch "$FAKE_DIR/audio-down"
BOLIDE_ALARM_AUDIO_WAIT_SECONDS=1 sh "$TONE_SH" || fail "audio timeout must not fail the unit"
[ "$(count "$FAKE_DIR/pactl.log" 'play-sample')" -eq 0 ] || fail "played with audio down"
grep -q 'ReleaseAudioLease s lease-7' "$FAKE_DIR/busctl.log" ||
    fail "lease not released when audio never came up"

reset
touch "$FAKE_DIR/upload-fails"
sh "$TONE_SH" || fail "upload failure must not fail the unit"
grep -q 'ReleaseAudioLease s lease-7' "$FAKE_DIR/busctl.log" || fail "lease leaked after upload failure"

reset
BOLIDE_ALARM_TONE="$TMP/missing.wav" sh "$TONE_SH" || fail "missing tone must not fail the unit"
[ ! -s "$FAKE_DIR/busctl.log" ] || fail "missing tone must not take a lease"

# --- packaging -------------------------------------------------------------
UNIT="$FILES/bolide-alarm-tone.service"
DROPIN="$FILES/alarmpresenter-tone.conf"
grep -Fxq 'BindsTo=alarmpresenter.service' "$UNIT" || fail "tone unit must stop when the presenter exits"
grep -Fxq 'After=alarmpresenter.service' "$UNIT" || fail "tone must not delay the presenter"
grep -Fxq 'ExecStart=/usr/libexec/bolide-alarm-tone' "$UNIT" || fail "tone ExecStart"
if grep -q '^\[Install\]' "$UNIT"; then fail "tone unit must not be boot-enabled"; fi
grep -Fxq 'Wants=bolide-alarm-tone.service' "$DROPIN" || fail "presenter must want the tone"
if grep -q '^Requires=' "$DROPIN"; then fail "the tone must never be required by the presenter"; fi
python3 - "$FILES/bolide-alarm.wav" <<'PY' || fail "alarm wav is not 16-bit mono PCM"
import sys, wave
w = wave.open(sys.argv[1])
assert w.getnchannels() == 1 and w.getsampwidth() == 2 and 1.0 < w.getnframes() / w.getframerate() < 3.0
PY

echo "alarm tone tests: ok"
