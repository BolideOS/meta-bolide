# Watch regression suite

Runs on a real watch over adb and prints one PASS or FAIL line per check.

    ANDROID_SERIAL=<watch> ./run.sh                 # everything but workouts
    ANDROID_SERIAL=<watch> ./run.sh settings apps   # only these sections

| Section | Checks |
|---|---|
| `services` | powerd, SensorFW, shell and app booster run; no pending sensor or display faults |
| `screen` | slowest of 12 wakes and screen-offs, and of 8 in quick succession, touch right after a wake, inactivity blank, no stuck-on screen after an app held it |
| `settings` | settings are accepted, survive a restart of powerd and the shell, and can be put back |
| `launchers` | every launcher opens and returns to the watch face, also after scrolling |
| `brightness` | no value can make the screen unreadable, flashlight gives the level back, three wakes brighten a dim screen |
| `quickpanel` | mute, airplane mode, brightness page, lock tile |
| `swipepages` | the pages left and right of the watch face for each arrangement |
| `apps` | cold and warm start of every installed app against 600 ms; an open app runs at normal priority and uses no CPU while idle |
| `stayon` | the screen stays on for 70 s of steady use |
| `workout` | start, profile, GPS, live page after a wake, powerd restart, stop, summary |

`workout` writes short workouts to the health database and prints their session
IDs, so it only runs when named.

The suite starts once the watch has been unused for 30 s (`IDLE` changes this).
If somebody touches the screen or presses the button it stops at once and puts
the settings back. The watch needs the English locale and the default 320x360
screen.
