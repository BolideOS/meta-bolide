#!/bin/sh
# Behaviour tests for bolide-audio-activity with a fake pactl and a fake
# PulseAudio runtime dir: no device, no PulseAudio.

set -eu

BASE=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$BASE/bolide-power-config/bolide-audio-activity.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/bolide-audio-activity.XXXXXX")
trap 'find "$TMP" -depth -delete' EXIT

fail()
{
    echo "FAIL: $*" >&2
    exit 1
}

cat >"$TMP/pactl" <<'EOF'
#!/bin/sh
echo "$PULSE_SERVER|${PULSE_COOKIE:-}|$*" >>"$FAKE_DIR/pactl.log"
[ -e "$FAKE_DIR/pactl-fails" ] && exit 1
[ "$1 $2" = "list short" ] || exit 1
case "$3" in
sinks) cat "$FAKE_DIR/sinks" ;;
sources) cat "$FAKE_DIR/sources" ;;
*) exit 1 ;;
esac
EOF
chmod +x "$TMP/pactl"

export FAKE_DIR="$TMP/state"
export BOLIDE_PACTL_BIN="$TMP/pactl"
export BOLIDE_USER_RUNTIME_DIR="$TMP/run"
export BOLIDE_PULSE_COOKIE="$TMP/cookie"

IDLE_SINK='0	alsa_output.speaker	module-alsa-card.c	s16le 2ch 48000Hz	SUSPENDED'
RUN_SINK='0	alsa_output.speaker	module-alsa-card.c	s16le 2ch 48000Hz	RUNNING'
BT_SINK='3	bluez_sink.C8_24_78_B6_4D_20.a2dp_sink	module-bluez5-device.c	s16le 2ch 44100Hz	RUNNING'
IDLE_SRC='1	alsa_input.mic	module-alsa-card.c	s16le 2ch 48000Hz	SUSPENDED'
MON_SRC='2	alsa_output.speaker.monitor	module-alsa-card.c	s16le 2ch 48000Hz	RUNNING'
RUN_SRC='1	alsa_input.mic	module-alsa-card.c	s16le 2ch 48000Hz	RUNNING'

reset()
{
    rm -rf "$FAKE_DIR" "$BOLIDE_USER_RUNTIME_DIR"
    mkdir -p "$FAKE_DIR" "$BOLIDE_USER_RUNTIME_DIR/pulse"
    : >"$FAKE_DIR/pactl.log"
    # A live pid and a socket, as when PulseAudio is up.
    echo $$ >"$BOLIDE_USER_RUNTIME_DIR/pulse/pid"
    python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' \
        "$BOLIDE_USER_RUNTIME_DIR/pulse/native" 2>/dev/null ||
        mkfifo "$BOLIDE_USER_RUNTIME_DIR/pulse/native"
    printf '%s\n' "$IDLE_SINK" >"$FAKE_DIR/sinks"
    printf '%s\n%s\n' "$IDLE_SRC" "$MON_SRC" >"$FAKE_DIR/sources"
    echo cookie >"$BOLIDE_PULSE_COOKIE"
}

# check <expected exit> <description>
check()
{
    rc=0
    sh "$SCRIPT" || rc=$?
    [ "$rc" -eq "$1" ] || fail "$2: exit $rc, expected $1"
}

# A socket-less runtime (fifo fallback) cannot satisfy -S; build the tests
# around a real socket or skip the "up" cases honestly.
reset
if [ ! -S "$BOLIDE_USER_RUNTIME_DIR/pulse/native" ]; then
    echo "SKIP: no python3 to create a unix socket" >&2
    exit 0
fi

reset
check 1 "all suspended, the monitor of a sink is ignored"
grep -q "^unix:$BOLIDE_USER_RUNTIME_DIR/pulse/native|$BOLIDE_PULSE_COOKIE|list short sinks" \
    "$FAKE_DIR/pactl.log" || fail "must talk to the user's server with its cookie"

reset
printf '%s\n' "$RUN_SINK" >"$FAKE_DIR/sinks"
check 0 "a running speaker sink is activity"

reset
printf '%s\n' "$BT_SINK" >"$FAKE_DIR/sinks"
check 0 "a running bluetooth sink is activity"

reset
printf '%s\n%s\n' "$RUN_SRC" "$MON_SRC" >"$FAKE_DIR/sources"
check 0 "a running capture source is activity"

reset
printf '%s\n' "$MON_SRC" >"$FAKE_DIR/sources"
check 1 "a running monitor alone is not activity"

reset
touch "$FAKE_DIR/pactl-fails"
check 2 "a failing pactl is unknown, never idle"

reset
: >"$FAKE_DIR/sinks"
: >"$FAKE_DIR/sources"
check 1 "no devices at all is idle"

# PulseAudio down must read as idle and must not run pactl: that would start
# it again through the socket.
reset
rm "$BOLIDE_USER_RUNTIME_DIR/pulse/pid"
check 1 "no pid file"
[ ! -s "$FAKE_DIR/pactl.log" ] || fail "pactl ran with PulseAudio down"

reset
echo 999999 >"$BOLIDE_USER_RUNTIME_DIR/pulse/pid"
check 1 "stale pid"
[ ! -s "$FAKE_DIR/pactl.log" ] || fail "pactl ran against a stale pid"

reset
echo garbage >"$BOLIDE_USER_RUNTIME_DIR/pulse/pid"
check 1 "garbage pid"

reset
rm "$BOLIDE_USER_RUNTIME_DIR/pulse/native"
check 1 "no socket"
[ ! -s "$FAKE_DIR/pactl.log" ] || fail "pactl ran without a socket"

echo "PASS: bolide-audio-activity"
