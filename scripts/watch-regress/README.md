# Watch regression suite

Runs on a real watch over adb and prints one PASS or FAIL line per check.

    ANDROID_SERIAL=<watch> ./run.sh                 # everything but workouts
    ANDROID_SERIAL=<watch> ./run.sh settings apps   # only these sections

| Section | Checks |
|---|---|
| `services` | powerd, SensorFW, shell and app booster run; no pending sensor or display faults; the shell finds every shared QML module |
| `dictation` | speech to text starts, and quits with the sound switched off once its caller has gone |
| `screen` | slowest of 12 wakes and screen-offs, and of 8 in quick succession, touch right after a wake, inactivity blank, no stuck-on screen after an app held it |
| `settings` | settings are accepted, survive a restart of powerd and the shell, and can be put back |
| `launchers` | every launcher opens and returns to the watch face, also after scrolling |
| `faces` | every watch face draws something on black and logs no error |
| `brightness` | no value can make the screen unreadable, flashlight gives the level back, three wakes brighten a dim screen |
| `quickpanel` | mute, airplane mode, brightness page, lock tile |
| `pickers` | a new volume survives leaving the Sound page at once; a swipe or a tap over the wallpapers changes nothing, Set does; holding one deletes it, but only after Delete; sliding over the colors picks one, backing out does not; a hold of three seconds on the watch face opens its Settings page |
| `swipepages` | the pages left and right of the watch face for each arrangement |
| `button` | the bottom button opens each page from a dark and a lit screen and from an app, and goes back; "Nothing" leaves the screen dark |
| `apps` | cold and warm start of every installed app against 600 ms; an open app runs at normal priority and uses no CPU while idle |
| `stayon` | the screen stays on for 70 s of steady use |
| `workout` | start, profile, GPS, live page after a wake, powerd restart, stop, summary |

`workout` writes short workouts to the health database and prints their session
IDs, so it only runs when named.

The suite starts once the watch has been unused for 130 s, so an app that was
left open has expired anyway (`IDLE` changes this). It does not start while a
workout is running.

If somebody touches the screen or presses a button it stops at once and puts
the settings back, including airplane mode, the watch face and its colors, the
wallpaper, the pull-down's tiles and the workout it started. It then compares
every setting with what it was before. Anything that could not be put back is
named in a FAIL line and kept in `/tmp/watch-regress/saved`, and the next run
tries again.

The watch needs the English locale and the default 320x360 screen.
