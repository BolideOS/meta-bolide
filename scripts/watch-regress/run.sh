#!/bin/sh
# run.sh [SECTION]...: run the regression suite on the connected watch.
# ANDROID_SERIAL selects the watch, CC the ARM compiler for touchgest.
set -e
: "${ANDROID_SERIAL:?set ANDROID_SERIAL to the watch}"
cd "$(dirname "$0")"
D=/tmp/watch-regress
gest=${TOUCHGEST:-./touchgest}
[ -x "$gest" ] || ${CC:-arm-linux-gnueabihf-gcc} -static -O2 -o "$gest" touchgest.c
adb shell mkdir -p $D
adb push "$gest" lib.sh suite.sh $D/ >/dev/null
adb shell "chmod 755 $D/touchgest; IDLE=${IDLE:-30} sh $D/suite.sh $*" </dev/null | sed -u 's/\r$//' | tee /tmp/watch-regress.log
tail -1 /tmp/watch-regress.log | grep -q '^== 0 failed'
