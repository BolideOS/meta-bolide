# bolide-band (Beluga)

BAND mode powers off the application processor and leaves the sensor-hub MCU
running: time, steps and (optionally) heart rate keep being recorded, and an
RTC alarm powers the watch back on. bolide-powerd decides when to enter it
(bedtime schedule, "Start now", vetoes such as a charger or a near alarm);
these root helpers do the hardware part.

| File | Role |
| --- | --- |
| `bolide-band-enter` (static unit, never enabled) | Consumes `/run/bolide/band/request`, sends the MCU frames, feeds dsme the wake-up time and powers off. Failures roll back and leave a reason in `/run/bolide/band/abort`. |
| `bolide-band-exit` (enabled) | On the next boot, if the entry marker exists, returns the MCU to normal mode and logs the window. |
| `bolide-rtc-alarm` | Reads and sets the PMIC RTC alarm; `bolide_rtc_alarm.c` documents the commands. |

State and logs are in `/var/lib/bolide-power-saver/`; the package ships the
directory (and a tmpfiles rule) because the enter unit opens its log there
before `ExecStart`.

`bolide-band-enter` checks the SHA-256 of `bolide-band-exit` and
`bolide-rtc-alarm` before every entry; the recipe fills those hashes in at
install time.

Heart rate in BAND needs a sensor-hub firmware that records it; stock firmware
turns it off. bolide-powerd only offers it when
`/var/lib/bolide-power-saver/band-hr-ok` exists. This repository does not
contain or flash any MCU firmware.

The MCU lights the BAND face when the wrist is lifted. With "Wake on tilt" off
in the BAND schedule the entry turns that off (`tilt=0` in the request) and only
the side button lights it. Both switches are kept by the MCU, so the exit, or a
rolled-back entry, turns back on what the entry turned off; the entry marker
says which (`hr0`, `tilt0`).
