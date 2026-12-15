#!/bin/sh
# timed is built without DSME, so its event machine stays frozen after every
# start until the Harmattan startup signal arrives on the system bus. Nothing
# else on this image emits it, so no alarm would ever fire: the presenter is
# only activated once timed releases the event. Emit the same signal timed's
# own test suite uses to unfreeze into USER mode. It runs as ExecStartPost of
# timed-qt5.service so every start, restart and crash restart is covered, and
# it never fails the unit: a missed unfreeze must not take timed down.

set -u

BUSCTL=${BOLIDE_BUSCTL_BIN:-busctl}
WAIT_STEPS=${BOLIDE_TIMED_UNFREEZE_WAIT_STEPS:-50}
STEP_SECONDS=${BOLIDE_TIMED_UNFREEZE_STEP_SECONDS:-0.1}
REPEAT_SECONDS=${BOLIDE_TIMED_UNFREEZE_REPEAT_SECONDS:-1}

emit()
{
    "$BUSCTL" --system emit /com/nokia/startup/signal \
        com.nokia.startup.signal desktop_visible
}

i=0
while [ "$i" -lt "$WAIT_STEPS" ]; do
    "$BUSCTL" --system status com.nokia.time >/dev/null 2>&1 && break
    i=$((i + 1))
    sleep "$STEP_SECONDS"
done

# timed signals READY before it subscribes to the startup signal, so pause
# briefly and emit once more to cover a subscription that lands late. The
# signal is idempotent.
sleep "$STEP_SECONDS"
emit || exit 0
sleep "$REPEAT_SECONDS"
emit || true
exit 0
