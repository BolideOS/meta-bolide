#!/bin/sh
# On-watch regression suite. Run it through run.sh, or see README.md.
. /tmp/watch-regress/lib.sh
SAVED=$D/saved
LAUNCHERS=/usr/share/bolide-launcher/applauncher

# Every setting is changed, read back, and read again after a restart of
# powerd and the shell.
DCONF="
/org/bolideos/settings/use-12h-format|true|false
/org/bolideos/settings/use-fahrenheit|true|false
/desktop/bolide/last-volume|40|70
/desktop/bolide/nightstand/enabled|true|false
/desktop/bolide/nightstand/delay|10|20
/desktop/bolide/nightstand/brightness|40|50
/desktop/bolide/swipe-pages|'workout,notifications'|'events,workout'
/desktop/bolide/applauncher|'file://$LAUNCHERS/000-vertical.qml'|'file://$LAUNCHERS/006-glances.qml'
/org/bolideos/calendar/week-start|1|0
/org/bolideos/calendar/view-mode|'week'|'month'
"
TILES=/desktop/bolide/quickpanel
# The settings the sections change. An empty saved value means "never set".
WALLPAPER=/desktop/bolide/background-filename
FACE=/desktop/bolide/watchface
COLOR=$FACE/foreground-color
COLORS="$COLOR $FACE/foreground-gradient-color $FACE/foreground-gradient-direction"
PICTURES=/usr/share/bolide-shell/wallpapers
# A copy of a wallpaper to delete. Its name puts it in front of the original.
COPY=008-celestial-aregress.jpg
KEYS="$(echo "$DCONF" | cut -d'|' -f1) /desktop/bolide/pre-mute-level $FACE $COLORS $WALLPAPER $TILES/slider $TILES/enabled"
# snapshot DIR: everything the sections change.
snapshot() {
    mkdir -p $1
    pjson GetActiveProfile > $1/profile
    pjson GetProfiles | grep -o '"id":"[^"]*"' | cut -d'"' -f4 > $1/profiles
    pjson GetBandSchedule | bandjson > $1/band
    pjson GetHealthSettings > $1/health
    pjson GetWorkoutProfiles > $1/workouts
    pjson GetButtons | sed -n 's/.*"action":"\([^"]*\)","code":750.*/\1/p' > $1/button
    pcall GetChargeLimitEnabled > $1/limit-on
    pcall GetChargeLimitPercent > $1/limit
    pcall GetDisplayTimeoutMs > $1/timeout
    level > $1/level
    echo $(($(radios) & 1)) > $1/radio-master
    for k in $KEYS; do echo "$k|$(dget $k)"; done > $1/keys
}
save() { rm -rf $SAVED.new; snapshot $SAVED.new; mv $SAVED.new $SAVED; }
# changed: the names of all settings that differ from what save() read.
changed() {
    rm -rf $D/now; snapshot $D/now
    for f in $(ls $D/now); do [ $f = keys ] || cmp -s $SAVED/$f $D/now/$f || echo $f; done
    diff $SAVED/keys $D/now/keys | sed -n 's/^[>+]\([^|]*\)|.*/\1/p'
    [ ! -e $SAVED/volume ] || echo volume
}
mce() { m=$1; shift; dbus-send --system --print-reply=literal --dest=com.nokia.mce /com/nokia/mce/request com.nokia.mce.request.$m string:/system/osso/dsm/display/display_brightness "$@"; }
# level [PERCENT]: reads or sets the screen brightness.
level() { if [ -n "$1" ]; then mce set_config variant:int32:$1 | awk '{print $NF}'; else mce get_config | awk '{print $NF}'; fi; }
# volume PERCENT: sets the level in PulseAudio, which the shell then shows
# and stores. Fails when PulseAudio did not take it.
volume() {
    pcall AcquireDetachedAudioLease si watch-regress 20000 >/dev/null; n=0
    while [ $n -lt 20 ]; do
        n=$((n + 1)); sleep 0.5
        a=$(user "busctl --user get-property org.pulseaudio.Server /org/pulseaudio/server_lookup1 org.PulseAudio.ServerLookup1 Address" 2>/dev/null | cut -d'"' -f2)
        steps=$(mainvolume "$a" Get StepCount) || continue
        [ "$steps" -gt 1 ] || continue
        step=$((($1 * (steps - 1) + 50) / 100))
        mainvolume "$a" Set CurrentStep variant:uint32:$step >/dev/null
        sleep 4   # the shell may still have a tapped level to hand over
        [ "$(mainvolume "$a" Get CurrentStep)" = $step ] && return
    done
    return 1
}
mainvolume() { user "dbus-send --peer=$1 --print-reply=literal /com/meego/mainvolume2 org.freedesktop.DBus.Properties.$2 string:com.Meego.MainVolume2 string:$3 $4" 2>/dev/null | grep -o 'uint32 [0-9]*' | cut -d' ' -f2 | grep . || [ $2 = Set ]; }
saved() { sed -n "s,^$1|,,p" $SAVED/keys; }
putkey() { v=$(saved $1); if [ -n "$v" ]; then dset $1 "$v"; else user "dconf reset $1"; fi; }
setbutton() { pcall SetButtonAction is 750 "$1" | grep -q true; }
putbutton() { setbutton "$(cat $SAVED/button)"; }

# Puts back what save() read. Safe to call twice, and after an abort.
restore() {
    [ -s $SAVED/keys ] || return
    powerdup; stopours; rm -f $PICTURES/*/$COPY
    # The stored volume only mirrors the level PulseAudio keeps.
    [ ! -s $SAVED/volume ] || { volume $(cat $SAVED/volume) && rm $SAVED/volume; }
    for k in $KEYS; do [ "$(dget $k)" = "$(saved $k)" ] || putkey $k; done
    [ "$(pjson GetActiveProfile)" = "$(cat $SAVED/profile)" ] || pcall SetActiveProfile s "$(cat $SAVED/profile)" >/dev/null
    pcall SetBandSchedule s "$(cat $SAVED/band)" >/dev/null
    pcall SetHealthSettings s "$(cat $SAVED/health)" >/dev/null
    putbutton
    pcall SetChargeLimitPercent $(cat $SAVED/limit) >/dev/null
    pcall SetChargeLimitEnabled $(cat $SAVED/limit-on) >/dev/null
    pcall SetDisplayTimeoutMs $(cat $SAVED/timeout) >/dev/null
    [ "$(level)" = "$(cat $SAVED/level)" ] || level $(cat $SAVED/level) >/dev/null
    [ $(($(radios) & 1)) = "$(cat $SAVED/radio-master)" ] || radios $(cat $SAVED/radio-master) 1
    old=$(field yoga < $SAVED/workouts); [ -n "$old" ] && pcall SetWorkoutProfile ss yoga "$old" >/dev/null
    # Only copies this suite made, not one that was there before.
    for id in $(pjson GetProfiles | grep -o '"id":"[^"]*regress[^"]*"' | cut -d'"' -f4); do
        grep -qxF "$id" $SAVED/profiles || pcall DeleteProfile s "$id" >/dev/null
    done
}
# finish [norestart]: puts everything back and checks that it is. What could
# not be put back stays in SAVED, and the next run tries again.
finish() {
    restore; left=$(changed)
    [ -z "$left" ] || { sleep 3; restore; left=$(changed); }
    logstop $1
    if [ -z "$left" ]; then rm -rf $SAVED; else fail "not put back, the next run tries again:" $left; fi
}
wactive() { pjson GetWorkoutState | grep -q '^{"active":true'; }
wbusy() { pjson GetWorkoutState | grep -qE '^\{"active":true|"status":"(starting|resuming|stopping)"'; }
# ours: the running workout is the one t_workout started, not the wearer's.
# Recent workouts come first in the state, so the last start time is its own.
ours() {
    [ -s $SAVED/workout ] || return
    t=$(($(pjson GetWorkoutState | grep -o '"start_timestamp_ms":[0-9]*' | tail -1 | cut -d: -f2) - $(cat $SAVED/workout)))
    [ $t -ge 0 ] && [ $t -lt 20000 ]
}
stopours() {
    n=0; while wbusy && ! wactive && [ $n -lt 20 ]; do sleep 1; n=$((n + 1)); done
    wactive && ours || return
    pcall StopWorkout >/dev/null
    n=0; while wbusy && [ $n -lt 30 ]; do sleep 1; n=$((n + 1)); done
}
# bandjson: the settings in the schedule on stdin, without its status.
bandjson() {
    j=$(cat); c=
    printf '{'; for k in enabled heart_rate bedtime_minute wake_minute min_battery_percent; do printf '%s"%s":%s' "$c" $k "$(echo "$j" | field $k)"; c=,; done; echo '}'
}
# radios [STATES MASK]: reads or changes the radio states; bit 0 is off in airplane mode.
radios() {
    if [ -n "$1" ]; then
        busctl call com.nokia.mce /com/nokia/mce/request com.nokia.mce.request req_radio_states_change uu $1 $2 >/dev/null; sleep 2
    else
        dbus-send --system --print-reply=literal --dest=com.nokia.mce /com/nokia/mce/request com.nokia.mce.request.get_radio_states | awk '{print $2}'
    fi
}

restart_powerd() { systemctl restart bolide-powerd; powerdup; sleep 4; }
# systemd reopens the log without emptying it, so old lines would stay behind.
restart_shell() { user "systemctl --user restart bolide-shell"; sleep 8; clearlog; }

t_services() {
    for s in bolide-powerd sensorfwd; do same "service $s" active "$(systemctl is-active $s)"; done
    for s in bolide-shell booster-qtcomponents-qt5; do same "user service $s" active "$(user "systemctl --user is-active $s")"; done
    x=$(pjson GetSensorDiagnostics)
    same "sensor backend" true "$(echo "$x" | field backend_ready)"
    same "no pending sensor changes" "[]" "$(echo "$x" | grep -o '"pending_sensor_states":\[[^]]*\]' | cut -d: -f2-)"
    same "display fault" "" "$(pjson GetDisplayState | field fault)"
    # The shell has an import path of its own.
    x=; for m in /usr/lib/qml/org/bolide/*; do [ -e /usr/lib/qt5/qml/org/bolide/${m##*/} ] || x="$x ${m##*/}"; done
    same "the shell finds every shared module" "" "$x"
}

# Listens without a word being said, then checks that nothing stays behind.
t_dictation() {
    [ -e /usr/bin/bolide-dictation-service ] || return
    same "dictation starts" "boolean true" "$(user "dbus-send --print-reply=literal --dest=org.bolideos.Dictation /org/bolideos/Dictation org.bolideos.Dictation.Start" | xargs)"
    sleep 2
    n=0; while pidof bolide-dictation-service >/dev/null && [ $n -lt 20 ]; do sleep 1; n=$((n + 1)); done
    below "dictation is gone after its caller left" $n 15 s
    n=0; while pidof pulseaudio >/dev/null && [ $n -lt 30 ]; do sleep 1; n=$((n + 1)); done
    below "sound is off again" $n 25 s
}

t_settings() {
    echo "$DCONF" > $D/dconf.new
    while IFS='|' read k a b; do
        [ -n "$k" ] || continue
        v=$a; [ "$(dget $k)" = "$a" ] && v=$b
        dset $k "$v"; echo "$k|$v|$(dget $k)"
    done < $D/dconf.new > $D/dconf.set
    while IFS='|' read k v r; do same "set $k" "$v" "$r"; done < $D/dconf.set

    n=steps_only; [ "$(cat $SAVED/profile)" = $n ] && n=week
    pcall SetActiveProfile s $n >/dev/null
    hr=true; [ "$(field heart_rate < $SAVED/band)" = true ] && hr=false
    same "band accepted" "b true" "$(pcall SetBandSchedule s "{\"enabled\":true,\"heart_rate\":$hr,\"bedtime_minute\":1395,\"wake_minute\":405,\"min_battery_percent\":12}")"
    same "charge limit accepted" "b true" "$(pcall SetChargeLimitPercent i 80)"
    same "screen timeout accepted" "b true" "$(pcall SetDisplayTimeoutMs i 15000)"
    same "charge limit switch accepted" "b true" "$(pcall SetChargeLimitEnabled b true)"
    wp=steps_only
    pjson GetWorkoutProfileChoices | grep -q '"health_outdoor"' && wp=health_outdoor
    same "workout profile accepted" "b true" "$(pcall SetWorkoutProfile ss yoga $wp)"
    copy=$(pjson GetProfile s week | sed 's/"id":"week"/"id":"regress_copy"/; s/"name":"[^"]*"/"name":"Regress"/; s/"builtin":true/"builtin":false/')
    id=$(pjson AddProfile s "$copy")
    case $id in *regress*) pass "profile added as $id";; *) fail "profile not added: $id";; esac

    check_powerd() {
        same "$1 active profile" $n "$(pjson GetActiveProfile)"
        pjson GetBandSchedule > $D/band
        same "$1 band times" "true $hr 1395 405 12" "$(field enabled <$D/band) $(field heart_rate <$D/band) $(field bedtime_minute <$D/band) $(field wake_minute <$D/band) $(field min_battery_percent <$D/band)"
        same "$1 charge limit" "b true i 80" "$(pcall GetChargeLimitEnabled) $(pcall GetChargeLimitPercent)"
        same "$1 screen timeout" "i 15000" "$(pcall GetDisplayTimeoutMs)"
        same "$1 workout profile" $wp "$(pjson GetWorkoutProfiles | field yoga)"
        same "$1 profile copy" Regress "$(pjson GetProfile s "$id" | field name)"
    }
    check_powerd "read back"
    restart_powerd; restart_shell
    check_powerd "after restart"
    while IFS='|' read k v r; do same "after restart $k" "$v" "$(dget $k)"; done < $D/dconf.set
    restore; restart_shell
    same "every setting is put back" "" "$(changed)"
}

t_launchers() {
    for f in $(ls $LAUNCHERS); do
        soff; dset /desktop/bolide/applauncher "'file://$LAUNCHERS/$f'"; mark; son 2
        swipe 160 330 160 60; o=$(panel)
        swipe 160 90 160 330; a=$(panel)
        swipe 160 330 160 60; swipe 160 300 160 80 0.8; swipe 160 300 160 80
        n=0; while [ $n -lt 6 ]; do n=$((n + 1)); swipe 160 90 160 330; b=$(panel); [ "$b" = "0,0" ] && break; done
        swipe 160 330 160 60; swipe 160 4 160 330
        same "launcher $f opens and closes" "0,1 0,0 0,0 0,0" "$o $a $b $(panel)"
    done
    putkey /desktop/bolide/applauncher
}

# Every watch face draws something on a black background, and logs no error.
t_faces() {
    dset $WALLPAPER "'solid:#000000'"
    for f in /usr/share/bolide-launcher/watchfaces/*.qml; do
        n=${f##*/}; dset $FACE "'file://$f'"; mark; son 2.5; shot face; soff
        e=$(since | grep -E "watchfaces|Cannot open|Error:" | head -1)
        # An empty screen is a picture of about 2 KB.
        b=$(wc -c </tmp/regress-face.png)
        if [ -n "$e" ]; then fail "face $n: $e"; elif [ "$b" -lt 6000 ]; then fail "face $n is empty"; else pass "face $n"; fi
    done
    rm -f /tmp/regress-face.png; putkey $FACE; putkey $WALLPAPER
}

backlight() { cat /sys/class/leds/lcd-backlight/brightness 2>/dev/null || cat /sys/class/backlight/*/brightness; }
pulldown() { soff; son 2; swipe 160 20 160 330 1.5; }
# Puts the tiles in known places, without Power off and Restart. A loaded song
# would move them.
placetiles() {
    user "busctl --user list" | grep -q '^org.bolideos.Music .*bolide-music' && { fail "close the music player first"; return 1; }
    order=; on=; c=
    for t in soundToggle airplaneModeToggle settingsButton bluetoothToggle wifiToggle hapticsToggle brightnessToggle lockButton; do
        order="$order$c<'$t'>"; on="$on$c'$t': <true>"; c=', '
    done
    for t in flashlightButton powerOffToggle rebootToggle musicButton; do on="$on, '$t': <false>"; done
    dset $TILES/slider "[$order]"; dset $TILES/enabled "{$on}"; sleep 1
    [ "$(dget $TILES/slider) $(dget $TILES/enabled)" = "[$order] {$on}" ] || { fail "could not arrange the tiles"; return 1; }
}
t_quickpanel() {
    placetiles || return
    pulldown
    a=$(dget /desktop/bolide/pre-mute-level); tap 70 122 1; b=$(dget /desktop/bolide/pre-mute-level)
    tap 70 122 1; c=$(dget /desktop/bolide/pre-mute-level)
    if [ "$a" = "$c" ] && [ "$a" != "$b" ]; then pass "mute and unmute"; else fail "mute: $a $b $c"; fi
    a=$(radios); tap 160 122 3; b=$(radios); tap 160 122 3; c=$(radios)
    if [ "$a" = "$c" ] && [ "$a" != "$b" ]; then pass "airplane mode on and off"; else fail "airplane mode: $a $b $c"; fi
    pulldown; swipe 260 170 60 170
    a=$(backlight); tap 70 122 1.5; tap 60 200 1; b=$(backlight); tap 260 200 1; c=$(backlight)
    if [ "$b" -lt "$a" ] && [ "$c" -gt "$b" ]; then pass "brightness page - and +"; else fail "brightness: $a $b $c"; fi
    tap 60 200 0.5; tap 60 200 0.5; soff; son 2
    same "a darker level is dropped when the screen goes off" "$a" "$(backlight)"
    pulldown; swipe 260 170 60 170
    s=$(now); $G 160 122 160 122 60 & r=$!; waitpanel off >/dev/null; below "lock tile to dark" $(($(now) - s)) 1000; wait $r
    sleep 1; putkey $TILES/slider; putkey $TILES/enabled
}

# page KEY: opens a Settings page.
page() { user "dbus-send --print-reply --dest=org.bolideos.Glances /org/bolideos/Glances org.bolideos.Glances.openSettingsPage string:$1" >/dev/null; sleep 2; }
# Settings pages that change something: only a deliberate tap may do it, and
# it has to stick after the page is closed.
t_pickers() {
    v=/desktop/bolide/last-volume; w="'file:///usr/share/bolide-shell/wallpapers/full/008-celestial-ascension.jpg'"
    restart_shell; son 1; page sound
    a=$(dget $v); x=90; y=260; b=$((a - 10)); [ $a -lt 10 ] && { x=260; y=90; b=$((a + 10)); }
    # PulseAudio is still starting when the page closes.
    echo $a > $SAVED/volume
    tap $x 265; swipe 90 180 230 184; sleep 12; same "volume sticks after leaving Sound" $b "$(dget $v)"
    son 1; page sound; tap $y 265; swipe 90 180 230 184; sleep 12; same "volume put back" $a "$(dget $v)"
    [ "$(dget $v)" != $a ] || rm $SAVED/volume
    dset $WALLPAPER "$w"; son 1; page wallpaper
    swipe 90 200 230 204; same "a swipe over the wallpapers picks none" "$w" "$(dget $WALLPAPER)"
    # The page opens with the wallpaper in use on the right; tap the one next to it.
    page wallpaper; tap 80 200 2; same "a tap only previews a wallpaper" "$w" "$(dget $WALLPAPER)"
    tap 240 325 1.5; [ "$(dget $WALLPAPER)" != "$w" ] && pass "Set applies it" || fail "Set did not change the wallpaper"
    # Holding one asks first. The copy takes the place of the original.
    for d in $PICTURES/*/; do cp $d/008-celestial-ascension.jpg $d/$COPY; done
    w="'file://$PICTURES/full/$COPY'"; dset $WALLPAPER "$w"; page wallpaper
    hold 240 200; same "holding a wallpaper deletes nothing yet" 1 "$(ls $PICTURES/full/$COPY | wc -l)"
    tap 80 325 1.5; same "Cancel keeps the wallpaper" "1 $w" "$(ls $PICTURES/full/$COPY | wc -l) $(dget $WALLPAPER)"
    hold 240 200; tap 240 325 2; same "Delete removes the picture and its previews" "" "$(ls $PICTURES/*/$COPY 2>/dev/null)"
    [ "$(dget $WALLPAPER)" != "$w" ] && pass "another wallpaper takes its place" || fail "the deleted wallpaper is still in use"
    # Back to the menu, then to the face.
    putkey $WALLPAPER; swipe 70 200 230 204; swipe 70 200 230 204

    # One colour, so that its button is on the left below the preview.
    dset $COLOR "'#ffffff'"; dset $FACE/foreground-gradient-color "''"; page facecolor
    tap 83 281 1.5; swipe 1 180 200 184; same "backing out of the colors picks none" "'#ffffff'" "$(dget $COLOR)"
    # Blue is on the right; the green part depends on where exactly.
    tap 83 281 1.5; $G 160 180 300 180 600; sleep 1.5; a=$(dget $COLOR)
    case $a in "'#00"??"ff'") pass "sliding to a color picks it";; *) fail "sliding to blue picked $a";; esac
    for k in $COLORS; do putkey $k; done; swipe 70 200 230 204; swipe 70 200 230 204

    # Three seconds on the watch face open the page Settings has for it.
    f=$(dget $FACE); soff; mark; son 2
    $G 160 180 160 180 2200; sleep 1.5; same "a short hold on the face does nothing" 0 "$(since | grep -c 'Opening settings page')"
    $G 160 180 160 180 3300; sleep 1.5; same "a long one opens the watch faces" 1 "$(since | grep -c 'Opening settings page watchface')"
    swipe 70 200 230 204; mark; swipe 160 330 160 60; a=$(panel); swipe 160 90 160 330
    same "one swipe back leads to the face" "0,1 0,0 $f" "$a $(panel) $(dget $FACE)"
}

t_screen() {
    worst_off=0; worst_on=0; n=0
    while [ $n -lt 12 ]; do
        n=$((n + 1))
        s=$(now); pcall RequestDisplayState b true >/dev/null; waitpanel on >/dev/null; t=$(($(now) - s)); [ $t -gt $worst_on ] && worst_on=$t
        sleep 1.5
        s=$(now); pcall RequestDisplayState b false >/dev/null & r=$!; waitpanel off >/dev/null; t=$(($(now) - s)); [ $t -gt $worst_off ] && worst_off=$t; wait $r
        sleep 1.5
    done
    below "slowest of 12 wakes" $worst_on 1200
    below "slowest of 12 screen-offs" $worst_off 1000
    # Off and on again in quick succession, without waiting for any reply.
    worst_off=0; worst_on=0; n=0
    while [ $n -lt 8 ]; do
        n=$((n + 1))
        s=$(now); pcall RequestDisplayState b true >/dev/null & waitpanel on >/dev/null; t=$(($(now) - s)); [ $t -gt $worst_on ] && worst_on=$t
        sleep 0.7
        s=$(now); pcall RequestDisplayState b false >/dev/null & waitpanel off >/dev/null; t=$(($(now) - s)); [ $t -gt $worst_off ] && worst_off=$t
        sleep 0.3
    done
    below "slowest of 8 quick wakes" $worst_on 1200
    below "slowest of 8 quick screen-offs" $worst_off 1000
    # Deep sleep, unless a tap on the dark screen has to wake the watch.
    case "$(pcall GetDisplayState | tr -d ' \\')" in
        *'"tap_enabled":true'*) easy=1 ;;
        *) easy=0 ;;
    esac
    same "touch controller sleeps as tap to wake asks" $easy "$(cat /sys/bus/i2c/drivers/cyttsp5_i2c_adapter/*/easy_wakeup_enable 2>/dev/null)"
    sleep 2
    mark; son 1; swipe 160 330 160 60; same "touch works right after a wake" "0,1" "$(panel)"
    swipe 160 4 160 330
    limit=$(($(cut -d' ' -f2 $SAVED/timeout) + 4000))
    below "goes dark when left alone" $(waitpanel off $((limit + 2000))) $limit
    # An app may hold the screen on. An off asked for meanwhile is refused, but
    # the screen must not stay lit afterwards. Only the caller can release its
    # hold, and each busctl call is a new caller, so let the hold run
    # out, but only after powerd's 3 s blank watchdog has looked.
    son 1; pcall AcquireDisplayInputLease si regress 6000 >/dev/null
    pcall RequestDisplayState b false >/dev/null; sleep 1
    same "an app can hold the screen on" on "$(panelon && echo on)"
    below "goes dark after an app let go of the screen" $(waitpanel off $((limit + 8000))) $((limit + 5000))
}

# Nothing may leave the wearer with a screen too dark to read.
t_brightness() {
    level 70 >/dev/null; same "brightness of -1 is refused" "false 70" "$(level -1) $(level)"
    level 1 >/dev/null; same "brightness has a floor" 10 "$(level)"
    # 60 is what apps assume until they have read the real level.
    for v in 70 60; do
        level $v >/dev/null; soff; son 1.5
        launchms asteroid-flashlight >/dev/null; swipe 5 180 260 180 2
        same "brightness $v after a short flashlight" $v "$(level)"
        launchms asteroid-flashlight >/dev/null; sleep 2; m=$(level); swipe 5 180 260 180 2
        same "flashlight at $v is bright, then gives it back" "100 $v" "$m $(level)"
    done
    # It holds the screen on while open, but not once it is closed.
    launchms asteroid-flashlight >/dev/null; sleep 1; swipe 5 180 260 180 2
    pcall RequestDisplayState b false >/dev/null &
    below "screen-off right after the flashlight" $(waitpanel off 5000) 1000
    level 20 >/dev/null; soff; sleep 13; n=0
    while [ $n -lt 3 ]; do
        n=$((n + 1)); pcall RequestDisplayState b true >/dev/null; sleep 0.7
        [ $n -lt 3 ] && { pcall RequestDisplayState b false >/dev/null & waitpanel off >/dev/null; sleep 0.3; }
    done
    n=0; while [ "$(level)" != 100 ] && [ $n -lt 10 ]; do sleep 0.3; n=$((n + 1)); done
    same "three wakes in a row make a dim screen bright" 100 "$(level)"
    level 40 >/dev/null; sleep 2.5; restart_powerd; restart_shell
    same "brightness after a restart" 40 "$(level)"
    level $(cat $SAVED/level) >/dev/null; soff
}

press() { $G button 750; sleep "${1:-1.2}"; }
# The bottom button, KEY_STEM_1.
t_button() {
    setbutton today || { fail "no button 750"; return; }
    dset /desktop/bolide/swipe-pages "'events,notifications'"
    for v in today:1,0 notifications:-1,0 launcher:0,1; do
        setbutton ${v%%:*}; soff; mark; s=$(now); $G button 750 & r=$!
        waitpanel on >/dev/null; below "button ${v%%:*} to lit" $(($(now) - s)) 1000; wait $r; sleep 1.2
        a=$(panel); press; b=$(panel); press; c=$(panel)
        same "button ${v%%:*} from dark, again and again" "${v#*:} 0,0 ${v#*:}" "$a $b $c"
    done
    setbutton today; soff; son 2; page display; mark; press 2
    same "button over Settings" 1,0 "$(panel)"
    setbutton screen; press; panelon && fail "button did not turn the screen off" || pass "button turns the screen off"
    setbutton none; press 2; panelon && fail "the button for nothing lit the screen" || pass "the button for nothing"
    putbutton; putkey /desktop/bolide/swipe-pages; soff
}

# Notifications, events and Start workout, one swipe from the watch face.
t_swipepages() {
    for v in "'events,notifications'" "'workout,notifications'" "'events,workout'"; do
        soff; dset /desktop/bolide/swipe-pages "$v"; mark; son 2
        swipe 280 180 40 180; a=$(panel); swipe 40 180 280 180; b=$(panel)
        swipe 40 180 280 180; c=$(panel); swipe 280 180 40 180; d=$(panel)
        same "swipe pages $v" "1,0 0,0 -1,0 0,0" "$a $b $c $d"
    done
    putkey /desktop/bolide/swipe-pages
}

apps() { sed -n 's/^Exec=\([^ ]*\).*/\1/p' /usr/share/applications/*.desktop; }
apppids() { ps w | grep "[/]usr/lib/$1.so\|[[]$1[]]" | awk '{print $1}'; }
appkill() { for p in $(apppids $1); do kill $p 2>/dev/null; done; }
# cputicks APP: CPU time used so far, in 1/100 s.
cputicks() { for p in $(apppids $1); do awk '{print $14 + $15}' /proc/$p/stat; return; done; echo 0; }
# launchms APP: starts the app and prints the time until its window is on screen.
launchms() {
    pcall RequestInteractionBoost i 5000 >/dev/null; mark; line=
    # Timed inside the user's session: a tap on the watch does not pay for su.
    s=$(user "date +%s%3N; exec /usr/bin/invoker --single-instance --type=qtcomponents-qt5 --no-wait /usr/lib/$1.so >/dev/null 2>&1")
    n=0; while [ $n -lt 100 ]; do line=$(since | grep -m1 "onWindowAdded:.*isInProcess=false"); [ -n "$line" ] && break; sleep 0.05; n=$((n + 1)); done
    t=$(echo "$line" | sed -n 's/.* at \([0-9]*\)$/\1/p'); echo $((${t:-$((s - 1))} - s))
}
t_apps() {
    for app in $(apps); do
        appkill $app; soff; son 1.5
        for run in cold warm; do
            t=$(launchms $app)
            # One retry, so a passing hiccup does not count as a slow app.
            [ $t -ge 0 ] && [ $t -le 600 ] || { sleep 1; appkill $app; sleep 1.5; t=$(launchms $app); }
            below "launch $app $run" $t 600
            [ $run = cold ] && same "priority of $app" 0 "$(for p in $(apppids $app); do awk '{print $19}' /proc/$p/stat; break; done)"
            # An open app that nobody touches must not keep redrawing. HRM animates while it measures.
            if [ $run = warm ] && [ $app != asteroid-hrm ]; then
                sleep 2.5; c=$(cputicks $app); sleep 2; below "idle CPU $app" $((($(cputicks $app) - c) / 2)) 5 %
            fi
            sleep 1; appkill $app; sleep 1.5
        done
    done
    soff
}

# The panel must stay lit for as long as it is being touched.
t_stayon() {
    for app in bolide-calculator bolide-calendar; do
        soff; son 1.5
        user "/usr/bin/invoker --single-instance --type=qtcomponents-qt5 --no-wait /usr/lib/$app.so" >/dev/null 2>&1; sleep 2
        n=0; dark=0; while [ $n -lt 30 ]; do n=$((n + 1)); tap $((60 + n % 3 * 90)) 210 2; panelon || dark=$((dark + 1)); done
        same "screen stays on during 70 s of use in $app" 0 $dark
        appkill $app; sleep 1
    done
    soff
}

# The workout page has to count on after a dark spell, so two screenshots differ.
t_livepage() {
    soff; dset /desktop/bolide/swipe-pages "'workout,notifications'"; son 1.5
    swipe 280 180 40 180; tap 56 109 3; soff; sleep 8; son 1.5
    shot 1; sleep 2; shot 2; soff
    cmp -s /tmp/regress-1.png /tmp/regress-2.png
    same "the workout page counts on after a wake" 1 $?
    putkey /desktop/bolide/swipe-pages
}

# Writes short workouts to the health database, so it only runs when asked for.
t_workout() {
    for w in yoga outdoor_walk outdoor_run hike; do
        date +%s%3N > $SAVED/workout
        s=$(now); pcall StartWorkout s $w >/dev/null; while ! wactive && [ $(($(now) - s)) -lt 16000 ]; do sleep 0.2; done
        below "start $w" $(($(now) - s)) 6000
        sleep 8; same "$w profile" "$(field $w < $SAVED/workouts)" "$(pjson GetActiveProfile)"
        [ $w = outdoor_walk ] && t_livepage
        case $w in yoga|outdoor_walk) gnss=inactive;; *) gnss=active;; esac
        same "$w GPS" $gnss "$(systemctl is-active bolide-hardware@gnss)"
        # The workout comes back once powerd has checked the hardware again.
        [ $w = outdoor_run ] && { s=$(now); restart_powerd; while ! wactive && [ $(($(now) - s)) -lt 30000 ]; do sleep 0.5; done
            below "$w back after a powerd restart" $(($(now) - s)) 20000; }
        # Stop has to work before that too.
        [ $w = hike ] && restart_powerd
        s=$(now); same "stop $w" "b true" "$(pcall StopWorkout)"; while wbusy && [ $(($(now) - s)) -lt 30000 ]; do sleep 0.2; done
        limit=5000; [ $w = hike ] && limit=20000; below "stop $w" $(($(now) - s)) $limit
        sleep 6; same "profile after $w" "$(cat $SAVED/profile)" "$(pjson GetActiveProfile)"
        same "GPS off after $w" inactive "$(systemctl is-active bolide-hardware@gnss)"
        id=$(pjson GetRecentWorkouts i 1 | field session_id); echo "INFO test workout $w $id"
        same "$w summary" true "$(pjson GetWorkoutSummary s "$id" | field found)"
    done
}

cd $D
: "${IDLE:=130}"
waitidle $IDLE
powerdup || { echo "FAIL powerd does not answer"; exit 1; }
wbusy && ! ours && { echo "FAIL a workout is running"; exit 1; }
# What a run that was cut off left behind.
[ ! -s $SAVED/keys ] || { echo "INFO putting back the settings of an earlier run"; finish; [ $fails -eq 0 ] || exit 1; }
guard
save; logstart
[ $# -gt 0 ] || set -- services screen brightness settings launchers faces quickpanel pickers swipepages button apps stayon dictation services
for t in "$@"; do echo "== $t"; t_$t; done
same "brightness unchanged" "$(cat $SAVED/level)" "$(level)"
finish; soff
echo "== $fails failed"
[ $fails -eq 0 ]
