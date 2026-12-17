#!/bin/sh
# Is anything actually playing or recording? Asked by powerd's audio lease
# idle watchdog while at least one audio lease is held.
#
#   exit 0  something is RUNNING (a sink, or a non-monitor source)
#   exit 1  PulseAudio is not up, or it is up and everything is idle/suspended
#   exit 2  cannot tell (pactl failed, no auth): the watchdog must not act
#
# It never starts PulseAudio: pulseaudio.socket is socket-activated, so a
# plain pactl against a stopped service would bring the whole stack back up.
# The pid file is the liveness check; the socket is not.

set -u

PACTL=${BOLIDE_PACTL_BIN:-pactl}
RUNTIME=${BOLIDE_USER_RUNTIME_DIR:-/run/user/1000}
COOKIE=${BOLIDE_PULSE_COOKIE:-/home/ceres/.config/pulse/cookie}
TIMEOUT=${BOLIDE_AUDIO_ACTIVITY_TIMEOUT_SECONDS:-3}

pid=$(cat "$RUNTIME/pulse/pid" 2>/dev/null) || exit 1
case "$pid" in
'' | *[!0-9]*) exit 1 ;;
esac
kill -0 "$pid" 2>/dev/null || exit 1
[ -S "$RUNTIME/pulse/native" ] || exit 1

PULSE_SERVER="unix:$RUNTIME/pulse/native"
export PULSE_SERVER
if [ -r "$COOKIE" ]; then
    PULSE_COOKIE=$COOKIE
    export PULSE_COOKIE
fi

# A hung pulseaudio must not hang the watchdog: bound every query.
query()
{
    if command -v timeout >/dev/null 2>&1; then
        timeout "$TIMEOUT" "$PACTL" "$@"
    else
        "$PACTL" "$@"
    fi
}

sinks=$(query list short sinks 2>/dev/null) || exit 2
sources=$(query list short sources 2>/dev/null) || exit 2

# Columns: index, name, module, sample spec, state. A monitor source mirrors a
# sink and says nothing about capture.
running=$(
    {
        printf '%s\n' "$sinks"
        printf '%s\n' "$sources" | grep -v '\.monitor[[:space:]]'
    } | awk '$NF == "RUNNING" { print "x"; exit }'
)
[ -n "$running" ] && exit 0
exit 1
