#!/bin/sh
# Thin busctl client for powerd's audio lease
# (org.bolideos.powerd.ProfileManager on the system bus).
#
#   bolide-audio-lease acquire <purpose> <ttl-ms> [detached]   prints the lease id
#   bolide-audio-lease renew   <lease-id> <ttl-ms>
#   bolide-audio-lease release <lease-id>
#   bolide-audio-lease state
#
# busctl opens one bus connection per call, so a script must use a detached
# lease: it is bounded by its TTL instead of by the caller's bus name.

set -u

BUSCTL=${BOLIDE_BUSCTL_BIN:-busctl}
SERVICE=org.bolideos.powerd
OBJECT=/org/bolideos/powerd
IFACE=org.bolideos.powerd.ProfileManager
CALL_TIMEOUT=${BOLIDE_AUDIO_LEASE_TIMEOUT_SECONDS:-5}

usage()
{
    echo "usage: ${0##*/} acquire <purpose> <ttl-ms> [detached] | renew <id> <ttl-ms> | release <id> | state" >&2
    exit 2
}

call()
{
    "$BUSCTL" --system --timeout="$CALL_TIMEOUT" call \
        "$SERVICE" "$OBJECT" "$IFACE" "$@"
}

# busctl prints the JSON reply as an escaped D-Bus string: s "{\"ok\":true,...}"
reply_ok()
{
    printf '%s\n' "$1" | grep -q 'ok\\":true'
}

reply_lease_id()
{
    printf '%s\n' "$1" | sed -n 's/.*leaseId\\":\\"\([^\\"]*\)\\".*/\1/p'
}

[ $# -ge 1 ] || usage
command=$1
shift

case "$command" in
acquire)
    [ $# -ge 2 ] || usage
    method=AcquireAudioLease
    [ "${3:-}" = detached ] && method=AcquireDetachedAudioLease
    reply=$(call "$method" si "$1" "$2") || exit 1
    reply_ok "$reply" || exit 1
    id=$(reply_lease_id "$reply")
    [ -n "$id" ] || exit 1
    printf '%s\n' "$id"
    ;;
renew)
    [ $# -ge 2 ] || usage
    reply=$(call RenewAudioLease si "$1" "$2") || exit 1
    reply_ok "$reply"
    ;;
release)
    [ $# -ge 1 ] || usage
    reply=$(call ReleaseAudioLease s "$1") || exit 1
    reply_ok "$reply"
    ;;
state)
    call GetAudioLeaseState
    ;;
*)
    usage
    ;;
esac
