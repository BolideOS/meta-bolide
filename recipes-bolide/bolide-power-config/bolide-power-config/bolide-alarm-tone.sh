#!/bin/sh
# Audible half of an alarm. ngfd plays the vibration alarm on its own with the
# audio stack off, so this only adds the tone: it leases the audio bundle from
# powerd, waits for PulseAudio, then loops the alarm sample until it is
# stopped. It runs as bolide-alarm-tone.service, which follows
# alarmpresenter.service, so dismiss, snooze and the presenter's 90 s
# auto-snooze all end the tone and release the lease. As a failsafe it also
# stops by itself after MAX_RING_SECONDS, so a presenter that outlives its
# window or keeps respawning can never ring a household awake for minutes.
# Every failure path exits quietly: the haptic alarm must never depend on this
# script.

set -u

TONE=${BOLIDE_ALARM_TONE:-/usr/share/sounds/bolide-alarm.wav}
SAMPLE=bolide-alarm
LEASE=${BOLIDE_AUDIO_LEASE_BIN:-/usr/libexec/bolide-audio-lease}
PACTL=${BOLIDE_PACTL_BIN:-pactl}
LEASE_TTL_MS=${BOLIDE_ALARM_LEASE_TTL_MS:-60000}
RENEW_EVERY_SECONDS=${BOLIDE_ALARM_RENEW_SECONDS:-20}
AUDIO_WAIT_SECONDS=${BOLIDE_ALARM_AUDIO_WAIT_SECONDS:-20}
LOOP_SECONDS=${BOLIDE_ALARM_LOOP_SECONDS:-1.5}
# The alarm sets its own level instead of inheriting the master volume, which
# defaults to 100 % and woke a household. It starts quiet and rises to a cap
# over the ramp, so the haptic alarm does the waking and the tone only backs
# it up. The sink volume is cubic: 6 % is about -73 dB, 12 % about -55 dB.
# The 20 % to 40 % first default (-42 to -24 dB) still woke people in the
# next room; the 6 % to 12 % pair was rated "about right" on the watch.
# The level is applied whatever the master volume or mute is, so a muted or
# near-silent watch still rings and a loud one never blasts.
START_VOLUME_PERCENT=${BOLIDE_ALARM_START_VOLUME_PERCENT:-6}
MAX_VOLUME_PERCENT=${BOLIDE_ALARM_MAX_VOLUME_PERCENT:-12}
RAMP_SECONDS=${BOLIDE_ALARM_RAMP_SECONDS:-20}
# Counted from the tone's own start, which is never before the presenter's, so
# it never ends before the presenter's 90 s auto-snooze does.
MAX_RING_SECONDS=${BOLIDE_ALARM_MAX_RING_SECONDS:-90}

lease_id=
saved_volume=
saved_mute=
level=
start_time=

cleanup()
{
    trap - EXIT
    "$PACTL" remove-sample "$SAMPLE" >/dev/null 2>&1
    [ -n "$saved_volume" ] &&
        "$PACTL" set-sink-volume @DEFAULT_SINK@ "$saved_volume" >/dev/null 2>&1
    [ -n "$saved_mute" ] &&
        "$PACTL" set-sink-mute @DEFAULT_SINK@ "$saved_mute" >/dev/null 2>&1
    [ -n "$lease_id" ] && "$LEASE" release "$lease_id" >/dev/null 2>&1
}
trap 'exit 0' TERM INT HUP
trap cleanup EXIT

sink_volume_percent()
{
    "$PACTL" get-sink-volume @DEFAULT_SINK@ 2>/dev/null |
        sed -n 's/.* \([0-9][0-9]*\)% .*/\1/p' | head -n 1
}

sink_mute()
{
    "$PACTL" get-sink-mute @DEFAULT_SINK@ 2>/dev/null | sed -n 's/^Mute: //p'
}

set_level()
{
    [ "$1" = "$level" ] && return
    level=$1
    "$PACTL" set-sink-volume @DEFAULT_SINK@ "${level}%" >/dev/null 2>&1
}

# Linear ramp from the start level to the cap over RAMP_SECONDS.
level_after()
{
    if [ "$RAMP_SECONDS" -le 0 ] || [ "$1" -ge "$RAMP_SECONDS" ]; then
        echo "$MAX_VOLUME_PERCENT"
    else
        echo $((START_VOLUME_PERCENT +
            (MAX_VOLUME_PERCENT - START_VOLUME_PERCENT) * $1 / RAMP_SECONDS))
    fi
}

prepare_volume_for_alarm()
{
    current=$(sink_volume_percent)
    muted=$(sink_mute)
    if [ "$muted" = yes ]; then
        saved_mute=yes
        "$PACTL" set-sink-mute @DEFAULT_SINK@ 0 >/dev/null 2>&1
    fi
    [ -n "$current" ] && saved_volume="${current}%"
    start_time=$(date +%s)
    set_level "$START_VOLUME_PERCENT"
}

[ -r "$TONE" ] || exit 0
lease_id=$("$LEASE" acquire alarm "$LEASE_TTL_MS" detached) || exit 0

waited=0
until "$PACTL" info >/dev/null 2>&1; do
    [ "$waited" -ge "$AUDIO_WAIT_SECONDS" ] && exit 0
    sleep 1
    waited=$((waited + 1))
done

"$PACTL" upload-sample "$TONE" "$SAMPLE" >/dev/null 2>&1 || exit 0
prepare_volume_for_alarm

since_renew=0
while "$PACTL" play-sample "$SAMPLE" >/dev/null 2>&1; do
    sleep "$LOOP_SECONDS"
    elapsed=$(($(date +%s) - start_time))
    [ "$elapsed" -ge "$MAX_RING_SECONDS" ] && break
    set_level "$(level_after "$elapsed")"
    since_renew=$((since_renew + 2))
    if [ "$since_renew" -ge "$RENEW_EVERY_SECONDS" ]; then
        "$LEASE" renew "$lease_id" "$LEASE_TTL_MS" >/dev/null 2>&1
        since_renew=0
    fi
done
exit 0
