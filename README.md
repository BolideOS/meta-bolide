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

## Install on a watch

```bash
# Build the .ipk (or grab from releases)
scp bolide-powerd_*.ipk root@192.168.2.15:/tmp/
ssh root@192.168.2.15 opkg install /tmp/bolide-powerd_*.ipk
```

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

## Beluga optional subsystem lifecycle

The Beluga image keeps MCE, DSME, timed, charger/fuel-gauge handling and USB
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

The sensor and touch units leave hardware teardown to systemd's ordered
`StopWhenUnneeded` job rather than waiting for that job from `ExecStop`.
Sensor status verifies the Android services stopped; touch status requires
the hardware unit to stop and easy-wake to read back as `0`. An accepted
stop job alone does not certify teardown.

The controller records `active`, `inactive`, `degraded` or `faulted` state plus
the reason below `/run/bolide/subsystems/`. A degraded GNSS request means the
vendor HAL started but the Geoclue provider is absent or failed; it never
synthesizes a successful GPS result. Inspect state with:

```bash
/usr/libexec/bolide-subsystemctl status
```

Wi-Fi, audio and modem terminal stop pairs are machine-readable for powerd. A
successful complete stop is `<subsystem>.state=inactive` with reason
`consumers-stopped-hardware-stopped`. `degraded` is reserved for a post-OFFLINE
PIL release whose remaining Wi-Fi/audio/modem rail or lock collapse evidence is
missing, unreadable, retained or unconfigured: the hardware reason must be
`wifi-collapse-*`, `audio-collapse-*` or `modem-collapse-*`, and the top-level reason is exactly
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
| Audio | audio modules/ADSP, PulseAudio, profiled, NGFD, optional MPRIS proxy |
| Modem | Beluga `rmt_storage` holder; no LTE demand by default |
| GNSS | vendor GNSS HAL, optional Geoclue Hybris provider |
| Sensors | OPPO `deamonserver`, vendor Sensors HAL, SensorFW |
| Touch | cyttsp5 easy-wake sysfs; no boot consumer, powerd-owned demand |

Permanent masks are reserved for obsolete/terminal services; gated units are
disabled rather than masked. `bolide-powerd.service` no longer pulls in BlueZ
at boot, and lower-level ConnMan/BlueZ/SensorFW starts receive matching
prerequisite drop-ins so a partial graph cannot be started accidentally.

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

The stock Beluga SensorFW core is built without the optional MCE or Luna
screen watcher. A verified on/off/on observation on the watch emitted Binder
setup records but no `BELUGA_STEP_SCREEN` records. The absent watcher rules
out that SensorFW callback as the cause of screen-off deactivation; a missing
record does not prove that the vendor HAL remained active or delivered steps.
Do not enable a screen watcher just to obtain the record: that would add
standby behavior and invalidate the stock-path comparison.

### Demand-controlled touch easy wake

Powerd may request `bolide-subsystem@touch.service` while a UI/touch-input lease
needs easy wake, then stop it when that demand ends. Touch is not enabled by any
boot target. The controller discovers exactly one bound
`cyttsp5_i2c_adapter` device, resolves its `easy_wakeup_enable`,
`easy_wakeup_gesture` and read-only `sleep_status` below `/sys/devices`, and
requires matching driver uevent plus an explicit production `gesture=0x01`
(decimal `1` is accepted only in source-test fixtures). Any ambiguous,
missing, moved or mismatched node faults the transaction.

Touch writes happen only after MCE is stably reporting display ON. If the
driver says `sleep_status=off` or MCE reports OFF, the controller faults with
`touch-display-must-be-on`; Powerd DisplayController owns the wake/blank
transaction and retries only after it has verified ON. Start writes `1` and
stop writes `0`, and both require exact read-back plus display-stable
verification. A rejected
sysfs write, including driver `-EBUSY`, is a fault suitable for retry, never
degraded success. The kernel applies `0` on the next blank as physical touch
power-off and `1` on the next blank as tap easy wake. This policy never writes
`sleep_status`, `gesture`, regulators or wake masks; button/lift wake, alarm,
MCE and charger wake paths are unchanged.

### Candidate USB device-suspend LPM

The Beluga kernel source now carries `qcom,hsusb-otg-lpm-on-dev-suspend` in its
OPPO DT unit. The Qualcomm USB driver consumes that capability only when
`CONFIG_BOLIDE_BELUGA_USB_LPM_ON_DEV_SUSPEND` resolves to `y`; the kernel
validation task checks both the resolved Kconfig and the applied source/DT
guard before compilation. The ADB gadget, `usb-moded` and charger graph are
unchanged. This is source-ready only: a later candidate-image A/B must qualify
connected and charging suspend, resume, USB reconnection, ADB and charger
current before accepting the capability.

The suspend helper is a one-shot initializer. It enables autosleep, waits for
the compositor to become ready, then performs at most one MCE restart and
observes bounded MCE/`mce_mux` settlement. It never writes
`/sys/power/wake_unlock`, does not disable fuel-gauge wakeup, and does not
`Require=mce.service`, so the restart cannot stop the helper. A compositor
timeout records degraded state and never triggers a restart. Set
`BOLIDE_MCE_RESTART_AFTER_COMPOSITOR_READY=0` in
`/etc/bolide/suspend-policy.conf` only after the registration path is qualified
without restart.

Journald has one canonical persistent configuration:
`/etc/systemd/journald.conf.d/99-bolide-persistent.conf`. It is capped at 8 MiB,
kept for one day and synchronized every 30 minutes.

PulseAudio's no-autospawn client policy remains enabled. Its user service and
socket are both disabled by default; the audio bundle starts both in order and
always issues verified terminal stops for NGFD, PulseAudio and its socket.

On stop, Wi-Fi now unloads `wlan` before writing the Kconfig-gated
`/sys/kernel/boot_wcnss/boot` control. That control only releases the WCNSS
driver's own `subsystem_put` reference; it does not force shutdown while other
holders remain. Audio unloads consumers/modules in reverse dependency order and
writes `0` to the existing `/sys/kernel/boot_adsp/boot` loader control, whose
driver releases a `modem` PIL reference on Beluga; there is no separate ADSP
subsystem node. Wi-Fi therefore requires the matching `wcnss` subsystem, and
audio requires the matching `modem` subsystem, to reach `OFFLINE`. There is no
guessed subsystem index and no force-shutdown sysfs path.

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
settings. It also verifies required MCE/DSME/android-init/USB/ADB/pm-service/
charger dependencies and verifies each drop-in only after its base unit exists.
This validates image construction only; suspend residency, wake
locks, radio restart, native GNSS, SensorFW sampling and alarm/charger behavior
still require on-device qualification.

Run the service policy branch tests with:

```bash
sh recipes-bolide/bolide-power-config/tests/test-subsystemctl.sh
sh recipes-bolide/bolide-power-config/tests/test-suspend-helper.sh
sh recipes-bolide/bolide-power-config/tests/test-kernel-power-candidates.sh
```

## Beluga user-manager lifecycle

The image keeps the user session resident in both compatibility and Week mode.
`bolide-user-lifecycle-init.service` preserves cold-boot alarm evidence, and
`bolide-user-warm.service` runs after powerd to enable linger, start the session,
verify the compositor/shell, and reassert display-off under a warmup lock.
Week therefore blanks MCE and removes optional hardware without paying a cold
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
