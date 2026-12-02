#!/bin/sh

set -u

RESULT_DIR=${BOLIDE_ANDROID_RESULT_DIR:-/run/bolide/android}
service=${1:-}

case "$service" in
    ''|*[!A-Za-z0-9_.-]*)
        logger -t bolide-android-oneshot "invalid service name"
        exit 2
        ;;
esac
shift

if [ "$#" -eq 0 ]; then
    logger -t bolide-android-oneshot "service=$service missing command"
    exit 2
fi

mkdir -p "$RESULT_DIR"
tmp="$RESULT_DIR/.${service}.$$"
rm -f "$RESULT_DIR/$service.result"

if "$@"; then
    printf 'success\n' > "$tmp"
    rc=0
else
    rc=$?
    printf 'failure:%s\n' "$rc" > "$tmp"
fi

mv "$tmp" "$RESULT_DIR/$service.result"
logger -t bolide-android-oneshot "service=$service result=$(cat "$RESULT_DIR/$service.result")"
exit "$rc"
