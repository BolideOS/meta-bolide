# Shared helpers for suite.sh. Sourced on the watch.
D=/tmp/watch-regress
G=$D/touchgest
PD="org.bolideos.powerd /org/bolideos/powerd org.bolideos.powerd.ProfileManager"
SESSION="XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-0 QT_QPA_PLATFORM=wayland QT_WAYLAND_DISABLE_WINDOWDECORATION=1"
user() { su - ceres -c "$SESSION $*" </dev/null; }
dget() { user "dconf read $1"; }
dset() { user "dconf write $1 \"$2\""; }
pcall() { busctl call --timeout=60 $PD "$@" 2>&1; }
# pjson METHOD [ARGS]: the reply as plain JSON.
pjson() { pcall "$@" | sed 's/^s "//; s/"$//; s/\\"/"/g'; }
# field KEY: the first scalar value of KEY in the JSON on stdin.
field() { grep -o "\"$1\":\(\"[^\"]*\"\|[^],}\"]*\)" | head -1 | sed 's/^"[^"]*"://; s/^"//; s/"$//'; }
esc() { sed 's/"/\\"/g'; }
now() { read u _ </proc/uptime; echo $((${u%.*} * 1000 + 10 * 1${u#*.} - 1000)); }

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
same() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1: expected '$2', got '$3'"; fi; }
below() { if [ "$2" -ge 0 ] && [ "$2" -le "$3" ]; then pass "$1 $2 ${4:-ms}"; else fail "$1 $2 ${4:-ms}, limit $3 ${4:-ms}"; fi; }

panelon() { ! grep -q "panel_power_on = 0" /sys/class/graphics/fb0/show_blank_event; }
# waitpanel on|off [LIMIT_MS]: the time it took, or -1.
waitpanel() {
    local s p t
    s=$(now)
    while :; do
        if panelon; then p=on; else p=off; fi
        t=$(($(now) - s))
        [ $p = "$1" ] && { echo $t; return; }
        [ $t -gt "${2:-8000}" ] && { echo -1; return; }
    done
}
son() { pcall RequestDisplayState b true >/dev/null; sleep "${1:-1.5}"; }
soff() { pcall RequestDisplayState b false >/dev/null; waitpanel off >/dev/null; sleep 0.5; }
tap() { $G $1 $2 $1 $2 60; sleep "${3:-0.4}"; }
swipe() { $G $1 $2 $3 $4 220; sleep "${5:-1.2}"; }
hold() { $G $1 $2 $1 $2 1300; sleep "${3:-1.5}"; }

# shot NAME: a screenshot in /tmp/regress-NAME.png; the shell writes it, not root.
shot() {
    rm -f /tmp/regress-$1.png
    dbus-send --system --print-reply --dest=org.nemomobile.lipstick /org/nemomobile/lipstick/screenshot \
        org.nemomobile.lipstick.saveScreenshot string:/tmp/regress-$1.png >/dev/null 2>&1
    sleep 0.5
}

# The shell logs to a file only while the suite runs: the journal keeps
# warnings and errors only. logstart restarts the shell when that is needed.
LOGDIR=/run/user/1000/systemd/user/bolide-shell.service.d
logstart() {
    user "systemctl --user show -p StandardError bolide-shell" | grep -q "file:/tmp/shell.err" && { clearlog; return; }
    mkdir -p $LOGDIR
    printf '[Service]\nStandardOutput=file:/tmp/shell.err\nStandardError=file:/tmp/shell.err\n' >$LOGDIR/regress-log.conf
    chmod 644 $LOGDIR/regress-log.conf
    user "systemctl --user daemon-reload"; restart_shell
}
logstop() {
    [ -e $LOGDIR/regress-log.conf ] || return
    rm -f $LOGDIR/regress-log.conf; rmdir $LOGDIR 2>/dev/null
    user "systemctl --user daemon-reload"
    [ "$1" = norestart ] || { user "systemctl --user restart bolide-shell"; rm -f /tmp/shell.err; }
}
log() { cat /tmp/shell.err; }
# Only its owner may empty a file in /tmp.
clearlog() { [ ! -e /tmp/shell.err ] || user ": >/tmp/shell.err"; }
mark() { LOGMARK=$(log | wc -c); }
since() { log | tail -c +$((LOGMARK + 1)) | tr -d '\000'; }
panel() { since | grep '\[NAV\] panel' | tail -1 | sed 's/.*panel //' | tr -d '"'; }

# Interrupts of the touch panel and the side button. Injected touches raise
# none. /proc/interrupts skips sleeping CPUs; /proc/stat does not.
TIRQ=$(awk -F: '/3-0024/{print $1+0}' /proc/interrupts)
KIRQ=$(awk -F: '/gpio_key/{print $1+0}' /proc/interrupts)
real() { awk -v t=$((TIRQ+3)) -v k=$((KIRQ+3)) '/^intr/{print $t, $k}' /proc/stat; }
# waitidle [SECONDS]: return once nobody has used the watch for SECONDS.
waitidle() {
    local n r q w
    n=0; w=0; r=$(real)
    while [ $n -lt "${1:-45}" ]; do
        sleep 3; q=$(real)
        if panelon || [ "$q" != "$r" ]; then n=0; else n=$((n + 3)); fi
        w=$((w + 1)); [ $((w % 20)) -eq 0 ] &&
            echo "INFO waiting for an idle watch, screen $(panelon && echo on || echo off)"
        r=$q
    done
}
# powerdup: wait until powerd answers, and the radio and display service it
# offers only while the shell runs.
powerdup() { local n; n=0; until pcall GetActiveProfile | grep -q '^s "' && busctl status com.nokia.mce >/dev/null 2>&1; do [ $n -lt 25 ] || return 1; sleep 1; n=$((n + 1)); done; }
# tree PID SKIP: every process below PID, except SKIP and what is below that.
tree() { local p; for p in $(pgrep -P $1); do [ $p = $2 ] || { tree $p $2; echo $p; }; done; }
# guard: stop this script and put everything back as soon as somebody touches
# the panel or presses a button, or when the link to the host is lost. Calls
# finish(), which removes SAVED.
guard() {
    ( trap '' HUP PIPE
      me=$BASHPID
      $G watch >/dev/null 2>&1 & w=$!
      while kill -0 $$ 2>/dev/null; do
        sleep 0.3
        kill -0 $w 2>/dev/null && continue
        # Nothing the script started may go on changing settings.
        kill -STOP $$; kill -9 $(tree $$ $me) $$ 2>/dev/null
        echo "ABORTED: the watch is in use"
        sleep 0.5; finish norestart
        exit
      done
      kill $w
      sleep 1
      [ ! -e $SAVED ] || finish >/dev/null 2>&1 ) &
}
