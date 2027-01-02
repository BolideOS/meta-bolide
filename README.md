# BolideOS

Standalone apps for [AsteroidOS](https://asteroidos.org/) watches.

BolideOS is not a fork of AsteroidOS — these are independent apps that install and run on stock AsteroidOS via `.ipk` packages. The `meta-bolide` Yocto layer can also be used to build custom images that include these apps.

## Repos

| Repo | Description |
|------|-------------|
| [bolide-launcher](https://github.com/BolideOS/bolide-launcher) | Launcher — watch face, app grid, notifications, quick settings, Garmin-style glances |
| [bolide-powerd](https://github.com/BolideOS/bolide-powerd) | Power management daemon — battery health, coulomb counting, power profiles |
| [bolide-settings](https://github.com/BolideOS/bolide-settings) | Settings app — power profiles UI, battery health display, airplane mode |
| [bolide-fitness](https://github.com/BolideOS/bolide-fitness) | Workout & fitness — HR zones, GPS tracks, activity types |
| [meta-bolide](https://github.com/BolideOS/meta-bolide) | Yocto/OE layer for building BolideOS apps |

## Beluga native power ownership

Beluga starts `bolide-powerd` in native display mode. Powerd shares its
system-bus connection with Lipstick's compositor grant and, only after that
grant, owns `com.nokia.mce` as a compatibility service. The installed MCE
package remains available for rollback, but `mce.service` is masked and has no
boot symlink. DSME and timed remain the safety and RTC/alarm owners.

Timed also requires `tzdata-timed`: ordinary zoneinfo does not provide its
timezone alias database. Its timezone-link directory is writable only by root
and the existing `sailfish-datetime` group, allowing the user-owned service to
apply validated timezone changes without broader capabilities.
The image's system localtime link follows timed's managed link so Settings,
watch faces and daemon-local timestamps use the same timezone.

Native blanking uses a seven-second inactivity timeout, serializes touch with
panel transitions, translates existing MCE clients through powerd and refreshes
battery/charger state from kernel uevents. The suspend helper waits for
powerd/compositor readiness and never restarts MCE.

Background lifecycle compatibility requests preserve the panel state when
there is no UI or physical-wake demand. Restoring a warm user session for
sync, audio or a pending alarm must not itself request display-on or restart
the shell because that unrequested display transition failed. UI/physical
wakes still request on; requests without the new field retain legacy behavior.
A failed panel request or readback rejects the transaction with a visible
fault, but retains an already healthy user/compositor session instead of
restarting it.

If native qualification fails, `/usr/libexec/bolide-rollback-native-mce`
removes the native-only mask/drop-in, stops the bridge owner, starts MCE and
powerd, restarts the shell so Lipstick discards the old grant, and restarts the
suspend initializer.

## Install on a watch

```bash
# Build the .ipk (or grab from releases)
scp bolide-powerd_*.ipk root@192.168.2.15:/tmp/
ssh root@192.168.2.15 opkg install /tmp/bolide-powerd_*.ipk
```

## Your own wallpapers

`scripts/push-wallpapers.py` makes the wallpapers on the watch match a folder on
your computer. Run it after every flash, because a flash puts the bundled
wallpapers back:

```bash
ANDROID_SERIAL=<watch> scripts/push-wallpapers.py ~/wallpapers
```

Without an argument it uses `$BOLIDE_WALLPAPERS`, or the folder `wallpapers` next
to this repository. A picture added to the folder is added to the watch, and one
deleted from the folder is deleted from the watch, bundled ones included. One
deleted on the watch, by holding it in the wallpaper picker, moves to `deleted/`
in the folder the next time, so it stays gone. `--check` only checks the pictures.
The script makes the picker previews itself.

## Film the watch screen

`scripts/watch-record/` makes a smooth mp4 of the watch screen for demos; see
its README.

Every picture must be exactly 512x512 pixels (JPEG, PNG or WebP). That is enough
for the largest screen AsteroidOS supports (480x480) and the part that moves on
a swipe. With a wrong size, an unreadable file or an empty folder the script stops
with an error and changes nothing on the watch. An AI agent that runs it must show
that error to the user, and must not resize or skip the picture itself.

## Build with Yocto

Add `meta-bolide` to your `bblayers.conf`:

```
BBLAYERS += "/path/to/meta-bolide"
```

Then build:

```bash
bitbake bolide-powerd bolide-settings
```

The configured beluga image uses `bolide-shell` (combined launcher/settings),
`bolide-powerd`, and `bolide-fitness`. For local shell development, also set
`EXTERNALSRC:pn-bolide-shell` to the shell checkout; its recipe has no remote
source fetch.

On updated build hosts, this layer uses the upstream whinlatter pseudo 1.9.3
revision to support GNU tar's `openat2` calls. This keeps the walnascar image
build compatible with Ubuntu 24.04 security updates without downgrading tar.

Lipstick initializes its notification database at runtime. The package keeps
the data directory but does not ship the database, WAL, or shared-memory file.
On an upgrade, its guard refuses to proceed if the old package still owns any
of those live paths or ownership cannot be verified. Do not remove the legacy
package or bypass the guard: opkg can unlink the old-owned data.

### Opt-in native display receiver

The Lipstick recipe also exports `org.bolideos.Compositor.Power1` at `/`.
This receiver is dormant until a connection from the process currently
owning `org.bolideos.powerd` acquires it. The grant is bound to that
connection's unique D-Bus name; MCE, owner loss and competing-controller
conflicts are fail-closed. Stock MCE display updates remain unchanged when no
grant has ever been acquired.

Owner loss revokes every write permission but permits explicit reauthorization
by a replacement powerd connection after the former unique connection has
exited. The replacement must own the powerd name and pass the same MCE-owner
checks; a still-live former connection or foreign-MCE conflict cannot be
bypassed. No display operation is automatically replayed on restart.

The grant's trace flag only enables the compositor's existing `frameSwapped`
callback and a `FramePresented(qlonglong monotonicNs)` instrumentation
signal. It adds no trace timestamp, logging or polling when disabled and is
not proof that a particular optical frame was visible. This patch exposes a
receiver only; it does not select the native backend or change the boot
interlock.

Run the isolated host receiver regression with:

```bash
recipes-nemomobile/lipstick/tests/test-compositor-power.sh
```

It applies the pinned 0001-0008 stack from the local Lipstick cache and
exercises grant ownership, conflict revocation, sender rejection and optional
frame tracing on a private `dbus-run-session` bus. It neither fetches nor
touches a device.

### Opt-in Catfish NanoHub host backend

The `lcd-tools` bbappend adds a write-only NanoHub implementation for Catfish
time, heart-rate, motion and step-counter controls. It is dormant by default:
the Hybris `libmcutool.so` path is unchanged unless one invocation explicitly
sets `LCD_TOOLS_NATIVE_NANOHUB=1`. The native backend has no periodic service,
read operation, firmware, flash, OLED loadswitch or `prepare-timepiece`
capability. Safe sysfs writes are limited to the documented mutex and
ambient/normal mode values.

The host-only protocol, safety, timeout and short-write fixture is:

```bash
tests/run-nanohub-tests.sh
```

Run that script from a clean checkout of the pinned lcd-tools patch result.
The synthetic trace fixture emits no output unless passed `--trace` and uses
fixed, non-user values. `tests/catfish-live-guard.sh` is the mandatory
fail-closed wrapper for any later live test; it rejects unknown/raw/destructive
operations and requires exact serial, recovery acknowledgements and a bounded
host log. Root feasibility, anti-brick rehearsal, safety tiers and the paired
Catfish A0-A4 evidence plan are recorded in
`../CATFISH_MCU_RE_FEASIBILITY.md`.

## Beluga optional subsystem lifecycle

The Beluga image keeps DSME, timed, charger/fuel-gauge handling and USB
recovery services in the normal boot graph. Optional Wi-Fi, Bluetooth, audio,
GNSS and sensor stacks are packaged but disabled by default. Start or stop a
complete dependency graph through one of these system units:

```bash
systemctl start bolide-subsystem@wifi.service
systemctl start bolide-subsystem@bluetooth.service
systemctl start bolide-subsystem@audio.service
systemctl start bolide-subsystem@modem.service
systemctl start bolide-subsystem@gnss.service
systemctl start bolide-subsystem@sensors.service
```

Stop uses the same instance name and reverses the consumer-prerequisite order:

```bash
systemctl stop bolide-subsystem@wifi.service
```

All seven bundle units leave hardware teardown to systemd's ordered
`StopWhenUnneeded` job rather than waiting for that job from `ExecStop`.
Status finalizes the pending stop only after the hardware unit terminates
and its fresh result plus hardware liveness agree. Sensor status also verifies
the Android services stopped; touch status requires easy-wake to read back
as `0`. Failed or missing terminal evidence remains a fault; qualified
Wi-Fi/Bluetooth/audio/modem collapse uncertainty remains degraded. An accepted stop job
alone does not certify teardown. Direct out-of-unit stops remain synchronous
and wait for a hardware unit that systemd is already deactivating instead of
running a second teardown beside it.

The controller records `active`, `inactive`, `degraded` or `faulted` state plus
the reason below `/run/bolide/subsystems/`. A degraded GNSS request means the
vendor HAL started but the Geoclue provider is absent or failed; it never
synthesizes a successful GPS result. Inspect state with:

```bash
/usr/libexec/bolide-subsystemctl status
```

Wi-Fi, Bluetooth, audio and modem terminal stop pairs are machine-readable for powerd. A
successful complete stop is `<subsystem>.state=inactive` with reason
`consumers-stopped-hardware-stopped`. `degraded` is reserved for a post-OFFLINE
PIL release whose remaining Wi-Fi/Bluetooth/audio/modem rail or lock collapse evidence is
missing, unreadable, retained or unconfigured: the hardware reason must be
`wifi-collapse-*`, `bluetooth-collapse-*`, `audio-collapse-*` or `modem-collapse-*`, and the top-level reason is exactly
`consumers-stopped;hardware-degraded:<hardware-reason>`. A core still ONLINE,
OFFLINING or unavailable, an unconfirmed or retained PIL reference/control, a
retained module, or missing PIL state is instead `faulted` with
`hardware-faulted:<hardware-reason>`. Consumer or unit failures use
`consumers-stop-failed` or `hardware-stop-failed`; absent current terminal
evidence uses `hardware-stop-state-missing`. The controller clears old
hardware state before each stop, so stale collapse evidence cannot qualify a
later transaction. The distinct audio never-started case is recorded as
`adsp-pil-never-started` only when the controller never created a module,
loader control or ADSP subsystem node; a disappeared post-start ADSP state is
an observable-state fault, not collapse success.

`status` validates the actual module/sysfs/Android-init state instead of
treating a `RemainAfterExit` systemd unit as proof. A stale or exited HAL moves
to `faulted`; the next explicit start restarts that hardware instance and only
publishes `active` after liveness succeeds. An audio start is fail-closed when
`audio_apr` is absent but the kernel still
exposes registered `apr_audio_svc` or `apr_voice_svc` platform drivers. Beluga
does not safely unregister those drivers during unload; attempting another
module insertion can duplicate-register them and kernel-oops. The controller
returns a terminal hardware fault before invoking `modprobe`, and a reboot is
required before that hardware graph can be reconsidered.

Bluetooth setup uses result files
written by `bolide-android-oneshot`, so a missing, failed or timed-out
`btnvtool`/vendor setup command cannot be reported as successful.

The bundles own these members:

| Bundle | Prerequisites and consumers |
| --- | --- |
| Wi-Fi | WCNSS control and `wlan` module, `wpa_supplicant`, ConnMan |
| Bluetooth | vendor BT configuration and HAL, bluebinder, BlueZ |
| Audio | audio modules/ADSP, PulseAudio, optional MPRIS proxy (profiled and NGFD are not in the bundle) |
| Modem | Beluga `rmt_storage` holder; no LTE demand by default |
| GNSS | vendor GNSS HAL, optional Geoclue Hybris provider |
| Sensors | OPPO `deamonserver`, vendor Sensors HAL, SensorFW |
| Touch | cyttsp5 easy-wake sysfs; no boot consumer, not used with the native display backend |

Permanent masks are reserved for obsolete/terminal services; gated units are
disabled rather than masked. `bolide-powerd.service` no longer pulls in BlueZ
at boot, and lower-level ConnMan/BlueZ/SensorFW starts receive matching
prerequisite drop-ins so a partial graph cannot be started accidentally.

Beluga sensor hardware restart recreates the OPPO data/control nodes. The
controller re-applies the boot-matched `snshub_data`/`sns_batch` `0664` and
`std_sns` `0777` modes before starting the vendor HAL, and treats missing or
wrong-mode nodes as a liveness fault. When the vendor Binder service is
unavailable, the Beluga plugin backs off fault-state HIDL discovery to once
per 30 seconds; healthy step/HR delivery uses the existing event path and does
not enter that retry delay.

The Beluga SensorFW Binder plugin has an opt-in
`stepcounter/binder_diagnostics` setting, disabled by default. It records
the selected hardware counter, the existing Binder setup results, and the
first matching event's receive and dispatch outcomes. The Beluga-only Binder
append applies its capability/setup patch first and the dependent `0009`
screen-transition patch immediately after it. The latter records at most one
actual screen-flag change into blank and its matching wake. It uses the
direct adaptor standby override plus the real Hybris standby/running state
and the result of the existing `ACTIVATE` call, while ignoring same-flag
override-driven calls. The patch leaves the `DeviceAdaptor` layout and
virtual table unchanged. It does not change sensor activation, report latency,
standby, or the number of HAL requests. For a controlled diagnostic run, use
a temporary copy of the active primary SensorFW configuration; preserve the
normal config directory and service arguments, and restore the stock
invocation afterward.
The core step-counter channel relays its timestamped `StepCounterChanged`
D-Bus signal only when a real value changes. Powerd consumes that signal for
immediate atomic persistence; there is no new timer or polling path. Reproduce
the patched channel/adaptor wire contract without a device using the pinned
patched SensorFW source:

```bash
recipes-nemomobile/sensorfw/tests/test-step-signal-relay.sh \
  /path/to/bitbake/work/sensorfw/+git/git
```

The stock Beluga SensorFW core is built without the optional MCE or Luna
screen watcher. A verified on/off/on observation on the watch emitted Binder
setup records but no `BELUGA_STEP_SCREEN` records. The absent watcher rules
out that SensorFW callback as the cause of screen-off deactivation; a missing
record does not prove that the vendor HAL remained active or delivered steps.
Do not enable a screen watcher just to obtain the record: that would add
standby behavior and invalidate the stock-path comparison.

### Demand-controlled touch easy wake

The default native display backend never starts or stops this bundle. The kernel
reads `easy_wakeup_enable` only while the touch controller goes to sleep, so
powerd clears the flag itself right before each panel-off request, and touch
input needs nothing after a wake. The rest of this section applies only to the
legacy MCE backend, where tap-to-wake can be on.

Powerd may request `bolide-subsystem@touch.service` while a UI/touch-input lease
needs easy wake, then stop it when that demand ends. Touch is not enabled by any
boot target. The controller discovers exactly one bound
`cyttsp5_i2c_adapter` device, resolves its `easy_wakeup_enable`,
`easy_wakeup_gesture` and read-only `sleep_status` below `/sys/devices`, and
requires matching driver uevent plus an explicit production `gesture=0x01`
(decimal `1` is accepted only in source-test fixtures). Any ambiguous,
missing, moved or mismatched node faults the transaction.

Touch writes happen only after powerd verifies `display_on=true` with applied
state. If the driver says `sleep_status=off` or powerd reports OFF, the controller faults with
`touch-display-must-be-on`; Powerd DisplayController owns the wake/blank
transaction and retries only after it has verified ON. Start writes `1` and
stop writes `0`, and both require exact read-back plus display-stable
verification. Settled touch-only transitions use the direct hardware/consumer
commands instead of a systemd unit handshake; start keeps a bounded 100 ms
display settle. Stop retries a rejected or mismatched `0` write twelve times at
100 ms spacing (bounded by the 1.2-second physical-off grace), and status
preserves that retryable touch reason instead of replacing it with a generic
hardware-unit fault. Powerd reconciles a touch-only retry after 250 ms. A rejected
sysfs write, including driver `-EBUSY`, is a fault suitable for retry, never
degraded success. The kernel applies `0` on the next blank as physical touch
power-off and `1` on the next blank as tap easy wake. This policy never writes
`sleep_status`, `gesture`, regulators or wake masks; button/lift, timed and
charger wake paths are owned by powerd and retained timed/DSME services.

### Candidate Beluga GPU power-level correction

The downstream GPU table is corrected to descending 307.2/200 MHz operating
levels followed by a 19.2 MHz maintenance level with no bus vote. KGSL excludes
the final level from governors; the old ascending table made `powersave`
select 307.2 MHz instead of a lower operating rate. No clock rate, voltage,
sensor or wake source is added or removed.

The boot policy selects the maximum operating frequency as KGSL's wake
default by reading the actual frequency-to-index table, with verified
read-back. This preserves the former 307.2 MHz wake rate on both old and
corrected kernels; `default_pwrlevel` is not an idle-frequency control.
Idle remains governed by devfreq and the existing clock/power-collapse paths.
The kernel source gate rejects unordered levels or a retained maintenance
bus vote. Host policy tests cover both table orders and invalid metadata.

This is a candidate until matched physical-button wake/navigation and
detached power measurements pass. A cached `gpuclk` value or generic runtime
PM `active` state does not establish that the GPU remains powered during
suspend. No standby saving or 770 ms wake qualification is claimed.

### Candidate USB device-suspend LPM

The Beluga kernel source now carries `qcom,hsusb-otg-lpm-on-dev-suspend` in its
OPPO DT unit. The Qualcomm USB driver consumes that capability only when
`CONFIG_BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND` resolves to `y`; the kernel
validation task checks both the resolved Kconfig and the applied source/DT
guard before compilation. The ADB gadget, `usb-moded` and charger graph are
unchanged. This is source-ready only: a later candidate-image A/B must qualify
connected and charging suspend, resume, USB reconnection, ADB and charger
current before accepting the capability.

#### Candidate FunctionFS bus-suspend release (default off)

`0027-usb-f_fs-release-autopm-on-bus-suspend.patch` adds
`CONFIG_BOLIDE_BELUGA_USB_FFS_LPM_ON_BUS_SUSPEND` (default `n`, depends on
`USB_F_FS` and the option above; not in `power-optimize.cfg`, and the config
verifier rejects `=y`). FunctionFS holds a UDC runtime-PM reference while
enabled, which kept `78d9000.usb` an active wake source for hours after a
connected host suspended the bus. With the option, the reference is dropped on
bus suspend and retaken on resume; a flag under a dedicated lock keeps the
get/put balanced across enable, disable, bus reset, failed enable and unbind.

* Only connected USB host suspend is targeted. It does not address the worn
  discharge rate.
* The 2 mA suspend current policy (`usb_gadget_vbus_draw` in the composite
  core) is untouched.
* With the option off every get/put call site is the stock code (`IS_ENABLED`
  guarded), so behaviour is unchanged; the pre-existing unbalanced put after a
  failed enable and the leak on unbind remain in that mode. With the option on,
  a flag under a dedicated lock fixes both, only the active function instance
  releases on unbind, and a failed get holds nothing.
* Qualification build: set `BOLIDE_QUALIFY_FFS_BUS_SUSPEND = "1"` (for example
  in `local.conf`). It merges `qualify-ffs-bus-suspend.cfg`, warns loudly, and
  the config verifier then requires the option `=y`; every other build requires
  it unset. Never set this in production images.
* With the option on, a failed PM get fails the enable (endpoints disabled, no
  `FUNCTIONFS_ENABLE`, error returned to the composite core). On resume the
  callback cannot fail: the bus has resumed, so the event is still sent, the
  failure is logged (`f_fs: UDC PM get failed on resume`) and the next resume
  or enable retries. A missing gadget returns -ENODEV (so enable fails).
  Source trace (kernel 4.9 tree): the held parent is the `ci13xxx_msm` platform
  device, set `pm_runtime_no_callbacks()`, so `runtime_error` (only written in
  `rpm_callback()`) is never set on it. At call time the get can only fail with
  -EACCES (runtime PM disabled: system-sleep late window or `ci13xxx_msm_remove`)
  or -ENODEV; both already make `rpm_check_suspend_allowed()` refuse a runtime
  suspend. An `RPM_ASYNC` resume that is merely queued returns 0 and its later
  outcome is invisible to this code. A balanced `get_noresume` fallback was
  evaluated and not added: it cannot wake a suspended device, is redundant while
  the error persists, and would suppress the resume retry. Whether adbd and the
  PHY survive LPM resume with the option on is still unproven; qualification
  needs the on-device A/B and is not a source-ready safety claim.
* Not qualified: no savings are claimed. ADB, adbd across LPM resume, charger
  current and reconnect need a matched on-device A/B, and flashing needs
  explicit approval.
* `tests/test-kernel-power-candidates.sh` runs a lifecycle model built from the
  patch's real helper, with the option off and on.

The suspend helper is a one-shot initializer. It enables autosleep only after
the compositor and native powerd display owner are ready. It never writes
`/sys/power/wake_unlock`, does not disable fuel-gauge wakeup, and does not
depend on `mce.service`. A compositor timeout records degraded state; a native
powerd timeout is terminal. It does not restart or settle any MCE wake lock.

Journald has one canonical persistent configuration:
`/etc/systemd/journald.conf.d/99-bolide-persistent.conf`. It is capped at 8 MiB,
kept for one day and synchronized every 30 minutes.

PulseAudio's no-autospawn client policy remains enabled. Its user service and
socket are both disabled by default; the audio bundle starts both in order and
always issues verified terminal stops for PulseAudio and its socket.

Vibration does not need audio. NGFD (the `ngf-client` backend behind
notifications, button feedback and the alarm haptics) drives the aw8624
vibrator directly and owns `com.nokia.NonGraphicFeedback1.Backend` on the
**system** bus, so `bolide-ngfd.service` is a system unit run as `ceres`
(~6 MB idle). `libngf-qt` only looks up that bus name and never D-Bus-activates
it, so the unit is started with every user session by a
`user@1000.service.wants` link; without it an alarm after a fresh boot does not
vibrate. The D-Bus activation file
`/usr/share/dbus-1/system-services/com.nokia.NonGraphicFeedback1.Backend.service`
stays for direct callers. It is not part of the audio bundle; the user
`ngfd.service` stays disabled. The profile (`profileclient -p general`) must not be `silent`, which
turns vibration off.

An audible alarm needs the audio bundle, so `bolide-alarm-tone.service` follows
`alarmpresenter.service` (a `Wants=` drop-in, never `Requires=`). It takes a
detached powerd audio lease (`bolide-audio-lease`, a busctl client of
`AcquireDetachedAudioLease`), waits for PulseAudio, loops
`/usr/share/sounds/bolide-alarm.wav` (generated by `gen-alarm-tone.py`) at an
alarm-owned level instead of the master volume (which defaults to 100 % and was
far too loud): the sink starts at 6 % (about -73 dB) and ramps linearly to a
12 % cap (about -55 dB) over 20 s, whatever the master volume or mute is. The
levels are `BOLIDE_ALARM_START_VOLUME_PERCENT`, `BOLIDE_ALARM_MAX_VOLUME_PERCENT`
and `BOLIDE_ALARM_RAMP_SECONDS` (set them with a drop-in `Environment=` on
`bolide-alarm-tone.service`). The presenter's one-off chime is lowered to 0.15 by
`asteroid-alarmclock-quiet-chime.patch`. The tone restores volume and mute and releases the lease when
the presenter stops (dismiss, snooze or its 90 s auto-snooze). The haptic alarm
starts at once; the tone follows once PulseAudio is up (about 5 s). Every
failure path of the tone exits quietly so the haptic alarm never depends on it.

timed is built without DSME, so after every start its event machine stays
frozen until the Harmattan `desktop_visible` signal reaches the system bus, and
nothing else on the image sends it: no alarm would fire and the presenter would
never be activated. `bolide-timed-unfreeze` (an `ExecStartPost=` drop-in on
`timed-qt5.service`) waits for `com.nokia.time`, then emits that signal, so every
start, restart and crash restart unfreezes. AsteroidOS's timed patch only asks
voland to show a dialog for events that carry a `type` attribute other than
`wakeup`; the Alarms plugin sets `type=clock`/`countdown`, but a hand-made
`timedclient-qt5 -e` event needs `type=clock` to reach the presenter.

On stop, Wi-Fi now unloads `wlan` before writing the Kconfig-gated
`/sys/kernel/boot_wcnss/boot` control. That control only releases the WCNSS
driver's own `subsystem_put` reference; it does not force shutdown while other
holders remain. Audio start runs `rmt_storage` first, loads the audio modules,
writes `1` to `/sys/kernel/boot_adsp/boot` (asynchronous) and waits for the
`modem` subsystem to reach `ONLINE`; without a running `rmt_storage` the modem
never comes up. Audio stop **does not unload the audio modules**: `rmmod`
hangs on Beluga (`audio_stub`, `audio_tfa98xx`) and `audio_bg_glink` and
`audio_hdmi` cannot load at all, so the modules stay resident and a later start
only re-writes the loader control. Stop stops the consumers, writes `0` to
`boot_adsp/boot`, whose driver releases a `modem` PIL reference on Beluga (there
is no separate ADSP subsystem node), waits for the modem to be `OFFLINE`, and
only then stops `rmt_storage`, because the modem's `restart_level` is `SYSTEM`
and losing its storage service while it is online reboots the watch. Wi-Fi
therefore requires the matching `wcnss` subsystem, and audio requires the
matching `modem` subsystem, to reach `OFFLINE`. There is no guessed subsystem
index and no force-shutdown sysfs path. The `boot_adsp/boot` control is
root-only, so `require-hardware audio`, which the PulseAudio unit runs
as the session user through `ExecCondition`, tests that the control
exists rather than that it is writable. `user_start` waits for a started user
unit to become `active` (`BOLIDE_SYSTEMD_START_WAIT_SECONDS`, default 30) and
clears a stale `failed` state before queuing it.

Bluetooth shares that WCNSS reference. The Bluetooth HAL opens its SMD
channels immediately, but Pronto creates them only after the host NV download,
about 3.5-4 s after the core boots, and `msm_smd_tty` gives up after 2 s and
shuts the core down again. Bluetooth start therefore holds `boot_wcnss/boot`
first, waits until `BOLIDE_WCNSS_BT_SETTLE_SECONDS` (default 8) have passed
since a fresh hold, and only then starts the HAL. A hold taken earlier, for
example by Wi-Fi, is not waited for again. Each of Wi-Fi and Bluetooth releases
the reference only when the other consumer (the `wlan` module or the BT HAL)
is no longer present, after finishing its own teardown.

Before the HAL starts, `bolide-bt-address` settles the watch's Bluetooth
address. It is kept in `/persist/bdaddr.txt`, which survives a reflash: the
one in use when the file is first written, else one derived from the serial
number. Delete the file, and the property
`persist.vendor.service.bdroid.bdaddr`, to get a new one.

`OFFLINE` proves the kernel reference-counted PIL shutdown path completed, but
the source still intentionally leaves Wi-Fi/audio/modem `degraded` by default. The
empty `BOLIDE_WCNSS_PIL_COLLAPSE_FILES` and
`BOLIDE_ADSP_PIL_COLLAPSE_FILES` settings are A/B-owned lists of exact
read-only `/sys` rail/lock state files. After device qualification identifies
those files, each must report `0` or `disabled` before the controller publishes
`inactive`. Missing files, retained values or additional PIL holders are
fail-safe degraded states.

Touch easy-wake is not changed by this candidate slice. Any later wake-policy
consumer must acquire an explicit `ui`/settings-style lease and remain opt-in;
it is not in the boot default, and no always-on rail was edited here.

This layer deliberately does not edit `bolide-powerd` consumers. They remain
a separate integration step and must request the named subsystem instances and
observe their state/reason files instead of assuming that a radio or sensor
start succeeded. Lower-level system services have dependency drop-ins so a
direct ConnMan, BlueZ or SensorFW start cannot omit its hardware prerequisites.

The `asteroid-image` rootfs post-process rejects missing bundle/drop-in files,
incorrect mask manager scope, re-enabled default user/system links, the old
HAL rename/kill helper, unsafe Android init starts, or conflicting journald
settings. It also verifies required powerd/DSME/android-init/USB/ADB/pm-service/
charger dependencies and verifies each drop-in only after its base unit exists.
This validates image construction only; suspend residency, wake
locks, radio restart, native GNSS, SensorFW sampling and alarm/charger behavior
still require on-device qualification.

Run the service policy branch tests with:

```bash
sh recipes-bolide/bolide-power-config/tests/test-subsystemctl.sh
sh recipes-bolide/bolide-power-config/tests/test-bt-address.sh
sh recipes-bolide/bolide-power-config/tests/test-suspend-helper.sh
sh recipes-bolide/bolide-power-config/tests/test-kernel-power-candidates.sh
```

## Beluga user-manager lifecycle

The image keeps the user session resident in both compatibility and Week mode.
`bolide-user-lifecycle-init.service` preserves cold-boot alarm evidence, and
`bolide-user-warm.service` runs after powerd to enable linger, start the session,
verify the compositor/shell, and reassert display-off under a warmup lock.
Week therefore blanks the native display and removes optional hardware without paying a cold
shell/compositor start on the next button press.

`bolide-powerd` owns the file transaction. Write the complete request to a
temporary file under `/run/bolide/user-lifecycle/`, then atomically rename it to
`transaction.request`. The watcher `bolide-user-policy.path` consumes it once.

```ini
version=1
operation=week-idle
profile=week
issued_unix=1700000000
expires_unix=1700000060
display=off
ui=idle
workout=idle
sync=idle
audio=idle
alarm=idle
communication=idle
settings=idle
pairing=idle
```

Every field is required. Duplicate/unknown lines, stale/future-issued requests,
expired requests, out-of-range decimal timestamps and any value other than the
exact idle/off state reject the transaction and keep `user@1000` running. A
normal request is:

```ini
version=1
operation=compat
profile=compat
issued_unix=1700000000
expires_unix=1700000060
```

Active work is represented by root-owned files ending in `.lease` under
`/run/bolide/user-lifecycle/leases/`:

```ini
version=1
owner=workout-recorder
kind=workout
active=1
expires_unix=1700000300
```

Allowed kinds are `ui`, `workout`, `sync`, `audio`, `alarm`, `communication`,
`settings` and `pairing`. Expiry is bounded to a signed 32-bit epoch before any
arithmetic. A malformed/oversized lease or a non-expired `active=1` lease is a
fail-safe veto. Unknown alarm/timed, pairing, settings, workout, sync or
notification state therefore means “do not blank or enter Week while user work
is active”.

The producer and consumer share this stop-generation contract:

```ini
# /run/bolide/user-lifecycle/stop.lock, consumer-owned
version=1
generation=1700000000-1700000060-123
mode=week
phase=checking
updated_unix=1700000000
```

The consumer creates the lock atomically, then persists the same marker as
`/var/lib/bolide/user-lifecycle/stop-in-progress` before applying the dormant
display state. The user manager stays alive and linger-enabled so wake is
resident. If powerd observes the lock while any demand remains or
appears, it must first publish/update a valid active lease and then atomically
publish this matching cancellation:

```ini
# /run/bolide/user-lifecycle/stop.cancel, producer-owned
version=1
generation=1700000000-1700000060-123
reason=alarm-demand
issued_unix=1700000000
```

The consumer rechecks request, display, leases, cancellation and warm shell
readiness after the lock grace window and again at commit. Cancellation or a
failed warm-shell check rolls back to `compat-emergency`. The runtime
lock/cancel and persistent in-progress marker are removed only after recovery
or a complete Week commit. `restore` and boot initialization recover an
interrupted marker fail-safely.
Lifecycle display reads and wake recovery use powerd's `GetDisplayState` and
`RequestDisplayState` methods, so MCE ownership remains inside powerd's
adapter rather than bypassing touch/display serialization.

The applied policy is machine-readable under `/run/bolide/user-lifecycle/`:
`desired`, `applied`, `mode`, `reason` and `updated`. A successful Week
transaction records `desired=off`, `applied=off`, `mode=week`. If stop or
verification fails, linger and the user are recovered, the persisted mode
becomes `compat-emergency`, and `applied=faulted` remains visible until a new
validated request succeeds.

Before committing Week, the lifecycle consumer requires
`/run/bolide/user-lifecycle/alarm.generation` and atomically publishes
`timed-loss.expected` with matching generation, `phase=stopping`,
`applied=stopping` and `alarm_generation`. A successful commit atomically
replaces it with `phase=committed,applied=off`; rollback, restore and emergency
recovery remove it. Powerd preserves
`alarm.generation` across the Week residency transition. Timed normally remains
available in the warm session; a timed unregister without exact Week evidence is
unknown-active/alarm state and must veto or cancel Week. The lifecycle helper
exposes `bolide-user-lifecyclectl timed-loss-expected [generation]` for the
committed query; the producer may use the stopping marker only while matching
the active `stop.lock` generation. The helper does not create or delete the
producer-owned alarm generation.

On a cold persisted Week boot, `/var/lib/bolide/user-lifecycle/alarm.generation`
is the durable producer-owned source. The init helper validates the same
single-line token, atomically recreates `/run/.../alarm.generation` and
publishes `timed-loss.expected` with `generation=boot-<epoch>`,
`mode=week,phase=boot,applied=off,alarm_generation=<token>` before publishing
runtime mode/applied state. Missing or invalid durable evidence clears stale
`/run` evidence and enters compat-emergency instead of synthesizing a Week
marker. Restore never modifies the durable token.

Wake restore is owned by the system bus. MCE's
`org.nemomobile.compositor.setUpdatesEnabled` call is D-Bus-activatable through
`bolide-user-restore.service`. For a persisted `week` mode, the helper first
atomically writes lifecycle `mode=compat` and removes committed stop/timed
evidence; the warm `user@1000` session is already running. This is a
lifecycle residency transition, not a change to powerd's selected Week profile.
If the durable transition cannot be persisted, the user remains stopped and an
ADB/display compatibility fault is requested. After a successful transition,
the helper waits for the user bus and `bolide-shell.service`, verifies the
compositor name, then requests MCE display-on and verifies MCE reports it on
before publishing `mode=compat,applied=on`. Powerd can request Week idle again
after the ordinary off/lease checks. A failed restore is retried once and falls
back to compat-emergency with ADB/display recovery; successful emergency
compatibility recovery is reported as `applied=faulted`, never as a clean
ordinary restore.
Init, restore and policy units each use a 480-second bound, above the fully
bounded start/UI/display retry sequence plus emergency ADB/display fallback.
All mutating commands serialize with target `util-linux-flock` for up to 450
seconds at the packaged `/usr/bin/flock.util-linux` path inside that service
bound; read-only status/expected-time queries do not acquire the mutation lock.

Run the user lifecycle tests with:

```bash
sh recipes-bolide/bolide-user-lifecycle/tests/test-user-lifecycle.sh
```

### Isolated qualification image builds

An opt-in qualification image built with a non-default `DEPLOY_DIR_IMAGE` can
be checked with
`asteroid/scripts/verify-beluga-artifacts.sh --deploy-dir <dir>`; the default
`--rootfs`/`--boot` follow that directory, and the stable
`asteroid-image-beluga.rootfs.ext4` link there must still resolve to the same
rootfs and `IMAGE_NAME`. An explicitly passed `--rootfs`/`--boot` is never
overridden. An alternate `DEPLOY_DIR_IMAGE` can make BitBake sstate cleanup
remove the canonical deploy artifacts, so afterwards the normal image must be
rebuilt and strictly verified.
