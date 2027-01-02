#!/bin/bash
# Films the watch screen: see README.md.
#   record.sh install            put the recorder into the running shell
#   record.sh clip NAME SCRIPT   run SCRIPT on the watch, film it to NAME.mp4
#   record.sh remove             take it out again
set -e
here=$(cd "$(dirname "$0")" && pwd)
: "${ANDROID_SERIAL:?set ANDROID_SERIAL}"
watch() { adb shell "$@" </dev/null; }

case $1 in
install)
    lib=$(mktemp --suffix=.so)
    ${CC:-arm-linux-gnueabihf-gcc} ${CFLAGS:-} -shared -fPIC -O2 -Wall \
        -o "$lib" "$here/framerec.c" -lEGL -lGLESv2 -ldl -lpthread
    watch 'mkdir -p /tmp/framerec; chown ceres /tmp/framerec'
    adb push "$lib" /tmp/framerec/framerec.so >/dev/null
    adb push "$here/on-watch.sh" /tmp/framerec/ >/dev/null
    rm -f "$lib"
    watch 'chmod 755 /tmp/framerec/framerec.so; sh /tmp/framerec/on-watch.sh install'
    ;;
remove)
    watch 'sh /tmp/framerec/on-watch.sh remove'
    ;;
clip)
    adb push "$3" /tmp/framerec/scene.sh >/dev/null
    watch 'sh /tmp/framerec/on-watch.sh clip'
    adb pull /tmp/framerec/clip.raw "$2.raw" >/dev/null
    python3 "$here/decode.py" "$2.raw" "$2.mp4"
    rm -f "$2.raw"
    ;;
*)
    sed -n '2,5p' "$0"
    exit 2
    ;;
esac
