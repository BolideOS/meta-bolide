# BolideOS: Replace upstream asteroid apps with bolide equivalents
# This bbappend swaps out the AsteroidOS apps we've forked for our
# renamed BolideOS versions.

# Remove upstream apps that we're replacing
IMAGE_INSTALL:remove = "asteroid-launcher asteroid-settings asteroid-calculator asteroid-calendar"

# Remove truly unused packages (no scenario where we want these)
IMAGE_INSTALL:remove = "ofono"
IMAGE_INSTALL:remove = "openssh-sftp-server openssh-scp"

# Optional Wi-Fi, Bluetooth, audio and sensor stacks are packaged but no longer
# enabled at boot. Their complete dependency graphs are owned by the
# bolide-subsystem@*.service instances. Native powerd owns the display and MCE
# compatibility name; DSME, timed, polkit, charger/fuel gauge and USB safety
# services remain required.

# Trim indirect dependencies that are wasteful on a watch
BAD_RECOMMENDATIONS += "systemd-networkd"
BAD_RECOMMENDATIONS += "systemd-resolved"
BAD_RECOMMENDATIONS += "kernel-module-nf-conntrack-ipv6"
BAD_RECOMMENDATIONS += "kernel-module-nf-conntrack-ipv4"

# Add bolide replacements + new apps
# bolide-shell combines launcher + settings in one process for faster settings access
IMAGE_INSTALL:append = " bolide-shell bolide-powerd bolide-fitness bolide-calculator bolide-calendar bolide-music bolide-power-config bolide-user-lifecycle bolide-ui fonts-roboto-condensed bolide-journald-persistent"
# BAND mode drives the Beluga sensor hub directly.
IMAGE_INSTALL:append:beluga = " bolide-band bolide-dictation"

bolide_policy_fail() {
    bbfatal "Bolide service policy assertion failed: $1"
}

bolide_policy_require_file() {
    test -e "$1" || test -L "$1" || bolide_policy_fail "missing $1"
}

bolide_disable_mce_boot() {
    rm -f "${IMAGE_ROOTFS}${systemd_system_unitdir}/multi-user.target.wants/mce.service"
    rm -f "${IMAGE_ROOTFS}${sysconfdir}/systemd/system/multi-user.target.wants/mce.service"
    rm -f "${IMAGE_ROOTFS}${sysconfdir}/systemd/system/mce.service"
    mkdir -p "${IMAGE_ROOTFS}${sysconfdir}/systemd/system"
    ln -s /dev/null "${IMAGE_ROOTFS}${sysconfdir}/systemd/system/mce.service"
}

bolide_policy_require_absent() {
    if test -e "$1" || test -L "$1"; then
        bolide_policy_fail "unexpected $1"
    fi
}

bolide_policy_require_link_target() {
    test -L "$1" || bolide_policy_fail "$1 is not a symlink"
    test "$(readlink "$1")" = "$2" || bolide_policy_fail "$1 does not point to $2"
}

bolide_policy_require_link_to_file() {
    link=$1
    expected=$2
    test -L "$link" || bolide_policy_fail "$link is not a symlink"
    target=$(readlink "$link")
    case "$target" in
        /*) resolved="${root}${target}" ;;
        *) resolved=$(realpath -m "$(dirname "$link")/$target") ;;
    esac
    test "$(realpath -m "$resolved")" = "$(realpath -m "$expected")" ||
        bolide_policy_fail "$link does not resolve to $expected"
}

bolide_policy_require_dropin() {
    unit_dir=$1
    dropin=$2
    unit=${dropin%%.d/*}
    bolide_policy_require_file "$unit_dir/$unit"
    bolide_policy_require_file "$unit_dir/$dropin"
}

bolide_policy_require_android_service_enabled() {
    service=$1
    rc=$2
    awk -v service="$service" '
        $1 == "service" && $2 == service {
            found = 1
            next
        }
        found && $1 == "disabled" {
            disabled = 1
            exit
        }
        found && $1 == "service" {
            exit
        }
        END {
            if (!found || disabled) {
                exit 1
            }
        }
    ' "$rc" || bolide_policy_fail "Android init service $service is absent or disabled"
}

bolide_assert_service_policy() {
    root="${IMAGE_ROOTFS}"
    systemd="${systemd_system_unitdir}"
    user_systemd="${systemd_user_unitdir}"
    sysconfig="${sysconfdir}/systemd"
    systemd_analyze=/usr/bin/systemd-analyze

    test -x "$systemd_analyze" ||
        bolide_policy_fail "host systemd-analyze is unavailable at $systemd_analyze"

    bolide_policy_require_file "$root${systemd}/bolide-hardware@.service"
    bolide_policy_require_file "$root${systemd}/bolide-subsystem@.service"
    bolide_policy_require_file "$root${libexecdir}/bolide-subsystemctl"
    bolide_policy_require_file "$root${libexecdir}/bolide-android-oneshot"
    bolide_policy_require_file "$root${libexecdir}/bolide-rollback-native-mce"
    bolide_policy_require_file "$root${sysconfdir}/bolide/subsystems.conf"
    bolide_policy_require_file "$root${sysconfdir}/bolide/suspend-policy.conf"
    if grep -q '^BOLIDE_TOUCH_SYSFS_TEST_ROOT=' \
        "$root${sysconfdir}/bolide/subsystems.conf"; then
        bolide_policy_fail "touch test sysfs root entered production policy"
    fi
    if grep -Eq '^BOLIDE_TOUCH_(READ|WRITE)_BIN=' \
        "$root${sysconfdir}/bolide/subsystems.conf"; then
        bolide_policy_fail "touch test I/O hook entered production policy"
    fi
    grep -Fq 'cyttsp5_i2c_adapter' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "touch subsystem lost its exact cyttsp driver gate"
    grep -Fq 'DRIVER=cyttsp5_i2c_adapter' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "touch subsystem does not validate driver uevent"
    if grep -Fq 'com.nokia.mce.request.req_display_state_on' \
        "$root${libexecdir}/bolide-subsystemctl"; then
        bolide_policy_fail "touch hardware controller can wake MCE display"
    fi
    if grep -Eq '[0-9]*>>?[[:space:]]*"?[$](TOUCH_SLEEP_STATUS|[{]TOUCH_SLEEP_STATUS[}])"?' \
        "$root${libexecdir}/bolide-subsystemctl"; then
        bolide_policy_fail "touch policy writes read-only sleep_status"
    fi
    grep -Fq 'consumers-stopped;hardware-degraded:' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "degraded stop terminal reason is not shared with consumers"
    grep -Fq 'consumers-stop-failed' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "consumer stop failure no longer has an exact fault reason"
    bolide_policy_require_file \
        "$root${systemd_unitdir}/user-preset/10-bolide-user.preset"
    bolide_policy_require_file \
        "$root${systemd}/bolide-user-lifecycle-init.service"
    bolide_policy_require_file \
        "$root${systemd}/bolide-user-policy.path"
    bolide_policy_require_file \
        "$root${systemd}/bolide-user-policy.service"
    bolide_policy_require_file \
        "$root${systemd}/bolide-user-restore.service"
    bolide_policy_require_file \
        "$root${systemd}/bolide-user-warm.service"
    bolide_policy_require_file \
        "$root${systemd}/user@.service"
    bolide_policy_require_file \
        "$root${datadir}/dbus-1/system-services/org.nemomobile.compositor.service"
    bolide_policy_require_file \
        "$root${sysconfdir}/dbus-1/system.d/bolide-user-lifecycle.conf"
    bolide_policy_require_file \
        "$root${sysconfdir}/bolide/user-lifecycle.conf"
    bolide_policy_require_file \
        "$root${localstatedir}/lib/bolide/user-lifecycle"
    bolide_policy_require_file "$root/usr/bin/flock.util-linux"
    test -x "$root/usr/bin/flock.util-linux" ||
        bolide_policy_fail "/usr/bin/flock.util-linux is not executable"
    grep -Fxq 'BOLIDE_USER_CONTROLLER_LOCK_WAIT=450' \
        "$root${sysconfdir}/bolide/user-lifecycle.conf" ||
        bolide_policy_fail "lifecycle controller lock wait does not fit service timeout"
    grep -Fxq 'TimeoutStartSec=480' \
        "$root${systemd}/bolide-user-lifecycle-init.service" ||
        bolide_policy_fail "lifecycle init timeout cannot cover restore recovery"
    grep -Fxq 'TimeoutStartSec=480' \
        "$root${systemd}/bolide-user-restore.service" ||
        bolide_policy_fail "lifecycle restore timeout cannot cover retry recovery"
    grep -Fxq 'TimeoutStartSec=480' \
        "$root${systemd}/bolide-user-policy.service" ||
        bolide_policy_fail "lifecycle stop timeout cannot cover rollback recovery"
    grep -Fq 'STOP_IN_PROGRESS_FILE="$VAR_DIR/stop-in-progress"' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "Week stop no longer persists a crash marker"
    grep -Fq 'STOP_LOCK_FILE="$STATE_DIR/stop.lock"' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "Week stop no longer publishes its shared lock"
    grep -Fq 'STOP_CANCEL_FILE="$STATE_DIR/stop.cancel"' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "Week stop no longer accepts producer cancellation"
    lifecycle_controller="$root${libexecdir}/bolide-user-lifecyclectl"
    grep -Fq 'ProfileManager.GetDisplayState' "$lifecycle_controller" ||
        bolide_policy_fail "restore no longer reads display state through powerd"
    grep -Fq 'ProfileManager.RequestDisplayState' "$lifecycle_controller" ||
        bolide_policy_fail "restore no longer requests display on through powerd"
    powerd_display_is_on=$(
        sed -n '/^powerd_display_is_on()/,/^}/p' "$lifecycle_controller"
    )
    printf '%s\n' "$powerd_display_is_on" |
        grep -Fq '"state_status":"applied"' ||
        bolide_policy_fail "restore accepts unverified powerd display state"
    printf '%s\n' "$powerd_display_is_on" |
        grep -Fq '"display_on":true' ||
        bolide_policy_fail "restore does not require display_on true"
    restore_display=$(
        sed -n '/^restore_display()/,/^}/p' "$lifecycle_controller"
    )
    printf '%s\n' "$restore_display" |
        grep -Fq 'powerd_display_on &&' ||
        bolide_policy_fail "restore does not request powerd display on"
    printf '%s\n' "$restore_display" |
        grep -Fq 'wait_powerd_display_on' ||
        bolide_policy_fail "restore does not verify applied powerd display on"
    grep -Fq 'if ! write_mode compat; then' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "Week wake can start user before durable mode invalidation"
    grep -Fq 'emergency_wake_transition_failure' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "failed durable wake transition has no no-user recovery"
    grep -Fq 'durable_resident_mode || return 1' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "enable-linger is not intrinsically durable-mode guarded"
    if grep -Fq 'enable_linger || true' \
        "$root${libexecdir}/bolide-user-lifecyclectl"; then
        bolide_policy_fail "lifecycle fail path ignores linger enable failure"
    fi
    grep -Fq 'read_alarm_generation' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "Week stop does not validate alarm generation"
    grep -Fq 'DURABLE_ALARM_GENERATION_FILE="$VAR_DIR/alarm.generation"' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "cold Week boot has no durable alarm provenance"
    grep -Fq 'boot off "$durable_alarm_generation"' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "cold Week boot does not publish reconstruction evidence"
    grep -Fq 'timed-loss-expected)' \
        "$root${libexecdir}/bolide-user-lifecyclectl" ||
        bolide_policy_fail "timed owner loss has no exact expectation gate"
    runtime_alarm_restore=$(
        sed -n '/^restore_runtime_alarm_generation()/,/^}/p' \
            "$root${libexecdir}/bolide-user-lifecyclectl"
    )
    printf '%s\n' "$runtime_alarm_restore" |
        grep -Fq 'mv "$tmp" "$ALARM_GENERATION_FILE"' ||
        bolide_policy_fail "cold Week boot cannot reconstruct runtime alarm state"
    if printf '%s\n' "$runtime_alarm_restore" |
        grep -Fq 'DURABLE_ALARM_GENERATION_FILE'; then
        bolide_policy_fail "lifecycle reconstruction targets producer alarm generation"
    fi
    if grep -Eq '(printf[^#]*>[[:space:]]*"?[$](DURABLE_ALARM_GENERATION_FILE|[{]DURABLE_ALARM_GENERATION_FILE[}])"?|mv[^#]*[$](DURABLE_ALARM_GENERATION_FILE|[{]DURABLE_ALARM_GENERATION_FILE[}]))' \
        "$root${libexecdir}/bolide-user-lifecyclectl"; then
        bolide_policy_fail "lifecycle consumer writes producer alarm generation"
    fi
    grep -Fq 'org.freedesktop.DBus.NameHasOwner' \
        "$root${libexecdir}/bolide-suspend-helper" ||
        bolide_policy_fail "suspend helper compositor probe can activate the user bus"
    grep -Fq 'org.freedesktop.DBus.Introspectable.Introspect' \
        "$root${libexecdir}/bolide-suspend-helper" ||
        bolide_policy_fail "suspend helper lacks compositor interface acknowledgement"
    compositor_owner_line=$(grep -Fn 'org.freedesktop.DBus.NameHasOwner' \
        "$root${libexecdir}/bolide-suspend-helper" | head -1 | cut -d: -f1)
    compositor_interface_line=$(grep -Fn \
        'org.freedesktop.DBus.Introspectable.Introspect' \
        "$root${libexecdir}/bolide-suspend-helper" | head -1 | cut -d: -f1)
    test -n "$compositor_owner_line" &&
        test -n "$compositor_interface_line" &&
        test "$compositor_owner_line" -lt "$compositor_interface_line" ||
        bolide_policy_fail "compositor interface probe is not owner-gated"
    bolide_policy_require_absent \
        "$root${localstatedir}/lib/bolide/user-lifecycle/mode"
    bolide_policy_require_absent \
        "$root${localstatedir}/lib/bolide/user-lifecycle/stop-in-progress"
    bolide_policy_require_absent \
        "$root${localstatedir}/lib/bolide/user-lifecycle/alarm.generation"
    bolide_policy_require_absent \
        "$root${localstatedir}/lib/systemd/linger/ceres"

    for dropin in \
        bolide-powerd.service.d/10-no-boot-radio.conf \
        wlan-module-load.service.d/10-bolide-bundle.conf \
        connman.service.d/10-bolide-bundle.conf \
        wpa_supplicant.service.d/10-bolide-bundle.conf \
        bluebinder.service.d/10-bolide-bundle.conf \
        bluetooth.service.d/10-bolide-bundle.conf \
        sensorfwd.service.d/10-bolide-bundle.conf
    do
        bolide_policy_require_dropin "$root${systemd}" "$dropin"
    done
    if grep -Eq 'mce\.service' \
        "$root${systemd}/bolide-powerd.service.d/10-no-boot-radio.conf"; then
        bolide_policy_fail "bolide-powerd still depends on MCE"
    fi
    grep -Fxq 'After=dbus.service' \
        "$root${systemd}/bolide-powerd.service.d/10-no-boot-radio.conf" ||
        bolide_policy_fail "bolide-powerd native lifecycle ordering is incomplete"
    grep -Fxq 'Environment=BOLIDE_NATIVE_DISPLAY=1' \
        "$root${systemd}/bolide-powerd.service.d/10-no-boot-radio.conf" ||
        bolide_policy_fail "bolide-powerd native display owner is not enabled"
    merged_powerd=$("$systemd_analyze" --root="$root" cat-config \
        systemd/system/bolide-powerd.service 2>/dev/null) ||
        bolide_policy_fail "offline merged bolide-powerd unit is unavailable"
    if printf '%s\n' "$merged_powerd" | grep -q 'mce\.service'; then
        bolide_policy_fail "merged Beluga powerd unit still depends on MCE"
    fi
    printf '%s\n' "$merged_powerd" |
        grep -Fxq 'After=dbus.service' ||
        bolide_policy_fail "merged bolide-powerd starts before native lifecycle"

    for dropin in \
        pulseaudio.service.d/10-bolide-hardware.conf \
        pulseaudio.socket.d/10-bolide-stop-when-unneeded.conf \
        mpris-proxy.service.d/10-bolide-hardware.conf
    do
        bolide_policy_require_dropin "$root${user_systemd}" "$dropin"
    done
    # ngfd is a system service started with the user session (libngf clients
    # never D-Bus-activate it), so haptics work without the audio bundle.
    bolide_policy_require_file "$root${systemd}/bolide-ngfd.service"
    bolide_policy_require_file "$root${systemd}/user@1000.service.wants/bolide-ngfd.service"
    bolide_policy_require_file \
        "$root${datadir}/dbus-1/system-services/com.nokia.NonGraphicFeedback1.Backend.service"
    bolide_policy_require_absent "$root${systemd}/multi-user.target.wants/bolide-ngfd.service"
    bolide_policy_require_absent "$root${sysconfig}/system/multi-user.target.wants/bolide-ngfd.service"
    # The alarm tone rides on the alarm presenter and leases audio on demand.
    bolide_policy_require_dropin "$root${user_systemd}" \
        "alarmpresenter.service.d/10-bolide-alarm-tone.conf"
    bolide_policy_require_file "$root${user_systemd}/bolide-alarm-tone.service"
    bolide_policy_require_file "$root${libexecdir}/bolide-alarm-tone"
    bolide_policy_require_file "$root${libexecdir}/bolide-audio-lease"
    bolide_policy_require_file "$root${datadir}/sounds/bolide-alarm.wav"
    bolide_policy_require_absent "$root${user_systemd}/default.target.wants/bolide-alarm-tone.service"
    if test -e "$root${user_systemd}/geoclue-providers-hybris.service"; then
        bolide_policy_require_dropin \
            "$root${user_systemd}" \
            "geoclue-providers-hybris.service.d/10-bolide-hardware.conf"
    fi

    # Optional system services are disabled, not masked or always started.
    for unit in connman.service wpa_supplicant.service bluebinder.service \
        bluetooth.service sensorfwd.service polkit.service ngfd.service \
        profiled.service obexd.service mpris-proxy.service
    do
        bolide_policy_require_absent "$root${sysconfig}/system/$unit"
    done

    for unit in pulseaudio.service profiled.service ngfd.service obex.service \
        mpris-proxy.service
    do
        bolide_policy_require_absent "$root${sysconfig}/user/$unit"
    done

    for link in \
        "$root${systemd}/multi-user.target.wants/sensorfwd.service" \
        "$root${systemd}/multi-user.target.wants/bolide-subsystem@touch.service" \
        "$root${systemd}/multi-user.target.wants/connman.service" \
        "$root${systemd}/multi-user.target.wants/wpa_supplicant.service" \
        "$root${systemd}/multi-user.target.wants/bluebinder.service" \
        "$root${systemd}/bluetooth.target.wants/bluetooth.service" \
        "$root${systemd}/basic.target.wants/wlan-module-load.service" \
        "$root${sysconfig}/system/multi-user.target.wants/sensorfwd.service" \
        "$root${sysconfig}/system/multi-user.target.wants/connman.service" \
        "$root${sysconfig}/system/multi-user.target.wants/wpa_supplicant.service" \
        "$root${sysconfig}/system/multi-user.target.wants/bluebinder.service" \
        "$root${sysconfig}/system/bluetooth.target.wants/bluetooth.service" \
        "$root${sysconfig}/system/basic.target.wants/wlan-module-load.service" \
        "$root${sysconfig}/system/multi-user.target.wants/bolide-subsystem@touch.service"
    do
        bolide_policy_require_absent "$link"
    done

    for link in \
        "$root${user_systemd}/default.target.wants/pulseaudio.service" \
        "$root${user_systemd}/default.target.wants/ngfd.service" \
        "$root${user_systemd}/default.target.wants/mpris-proxy.service" \
        "$root${user_systemd}/sockets.target.wants/pulseaudio.socket" \
        "$root${sysconfig}/user/default.target.wants/pulseaudio.service" \
        "$root${sysconfig}/user/default.target.wants/ngfd.service" \
        "$root${sysconfig}/user/default.target.wants/mpris-proxy.service" \
        "$root${sysconfig}/user/sockets.target.wants/pulseaudio.socket"
    do
        bolide_policy_require_absent "$link"
    done

    # Existing required services remain present and linked by their recipes.
    for unit in dsme.service android-init.service usb-moded.service
    do
        bolide_policy_require_file "$root${systemd}/$unit"
        bolide_policy_require_absent "$root${sysconfig}/system/$unit"
        bolide_policy_require_link_to_file \
            "$root${systemd}/multi-user.target.wants/$unit" \
            "$root${systemd}/$unit"
    done
    bolide_policy_require_file "$root${systemd}/mce.service"
    bolide_policy_require_absent \
        "$root${systemd}/multi-user.target.wants/mce.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/multi-user.target.wants/mce.service"
    bolide_policy_require_link_target \
        "$root${sysconfig}/system/mce.service" /dev/null
    bolide_policy_require_file \
        "$root${systemd}/android-tools-adbd.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/android-tools-adbd.service"
    bolide_policy_require_link_to_file \
        "$root${sysconfig}/system/basic.target.wants/android-tools-adbd.service" \
        "$root${systemd}/android-tools-adbd.service"
    bolide_policy_require_file "$root${systemd}/bolide-powerd.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/bolide-powerd.service"
    bolide_policy_require_link_to_file \
        "$root${systemd}/multi-user.target.wants/bolide-powerd.service" \
        "$root${systemd}/bolide-powerd.service"
    bolide_policy_require_file "$root${systemd}/suspend-helper.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/suspend-helper.service"
    bolide_policy_require_link_to_file \
        "$root${sysconfig}/system/multi-user.target.wants/suspend-helper.service" \
        "$root${systemd}/suspend-helper.service"
    bolide_policy_require_link_to_file \
        "$root${sysconfig}/system/multi-user.target.wants/bolide-user-lifecycle-init.service" \
        "$root${systemd}/bolide-user-lifecycle-init.service"
    bolide_policy_require_link_to_file \
        "$root${sysconfig}/system/multi-user.target.wants/bolide-user-policy.path" \
        "$root${systemd}/bolide-user-policy.path"
    bolide_policy_require_link_to_file \
        "$root${sysconfig}/system/multi-user.target.wants/bolide-user-warm.service" \
        "$root${systemd}/bolide-user-warm.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/multi-user.target.wants/bolide-user-policy.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/multi-user.target.wants/bolide-user-restore.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/user@1000.service"
    bolide_policy_require_absent \
        "$root${sysconfig}/system/user@.service"
    bolide_policy_require_file "$root${user_systemd}/timed-qt5.service"
    bolide_policy_require_link_to_file \
        "$root${user_systemd}/default.target.wants/timed-qt5.service" \
        "$root${user_systemd}/timed-qt5.service"

    bolide_policy_require_link_target \
        "$root${sysconfig}/user/asteroid-btsyncd.service" /dev/null

    if grep -q 'modprobe -a audio_' "$root/init.rc"; then
        bolide_policy_fail "android init still loads audio modules"
    fi
    if grep -q '/dev/wcnss_wlan 1' "$root/init.rc"; then
        bolide_policy_fail "android init still enables WCNSS unconditionally"
    fi
    bolide_policy_require_android_service_enabled pm-service "$root/init.rc"
    awk '
        $1 == "service" && $2 == "pm-service" {
            found = 1
            next
        }
        found && $1 == "class" && $2 == "core" {
            core = 1
            exit
        }
        found && $1 == "service" {
            exit
        }
        END {
            if (!core) {
                exit 1
            }
        }
    ' "$root/init.rc" ||
        bolide_policy_fail "pm-service is not owned by Android init class core"
    for service in vendor.bluetooth-1-0 vendor.sensors-hal-1-0 \
        gnss_service_becurx nfc_hal_service deamonserver \
        config_bt_addr config_bluetooth
    do
        grep -q "^service $service " "$root/init.rc" ||
            bolide_policy_fail "android init is missing $service"
        awk -v service="$service" '
            $1 == "service" && $2 == service {
                found = 1
                next
            }
            found && $1 == "service" {
                exit
            }
            found && $1 == "disabled" {
                disabled = 1
                exit
            }
            END {
                if (!disabled) {
                    exit 1
                }
            }
        ' "$root/init.rc" ||
            bolide_policy_fail "android init does not disable $service"
    done

    grep -q '^Modules=.*battery-udev' "$root${sysconfdir}/mce/10mce.ini" ||
        bolide_policy_fail "MCE battery/charger module is disabled"
    grep -q '^service config_bt_addr /usr/libexec/bolide-android-oneshot ' \
        "$root/init.rc" ||
        bolide_policy_fail "BT address setup no longer records a result"
    grep -q '^service config_bluetooth /usr/libexec/bolide-android-oneshot ' \
        "$root/init.rc" ||
        bolide_policy_fail "BT setup no longer records a result"
    grep -Fq 'ANDROID_RESULT_DIR' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "BT setup result markers are not consumed"
    grep -Fq 'user_systemctl stop --no-block "$unit"' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "user stop jobs are no longer non-blocking and verified"
    grep -Fq '"$SYSTEMCTL_BIN" stop --no-block "$unit"' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "system stop jobs are no longer non-blocking and verified"
    grep -Fq 'printf '"'"'0\n'"'"' > "$WCNSS_PIL_CONTROL"' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "Wi-Fi stop does not release its WCNSS PIL reference"
    grep -Fq 'printf '"'"'0\n'"'"' > "$ADSP_BOOT_CONTROL"' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "audio stop does not release its ADSP PIL reference"
    grep -Fq 'wait_subsystem_state "$pil_name" OFFLINE' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "PIL stop is not verified against actual OFFLINE state"
    grep -Fq 'collapse_evidence_ready "$subsystem"' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "PIL stop can ignore rail and lock collapse evidence"
    if grep -Fq 'collapse-offlining-verified' \
        "$root${libexecdir}/bolide-subsystemctl"; then
        bolide_policy_fail "PIL OFFLINING state is accepted as collapse evidence"
    fi
    if grep -Fq 'subsystem_state adsp' \
        "$root${libexecdir}/bolide-subsystemctl"; then
        bolide_policy_fail "audio incorrectly assumes a separate ADSP PIL"
    fi
    grep -Fq 'pil_name=modem' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "audio does not use the modem PIL terminal state"
    grep -Fq 'adsp-pil-never-started' \
        "$root${libexecdir}/bolide-subsystemctl" ||
        bolide_policy_fail "audio never-started state is not explicit"
    bolide_policy_require_file \
        "$root${sysconfdir}/modprobe.d/20-bolide-audio-autoload.conf"
    for module in \
        audio_apr \
        audio_adsp_loader \
        audio_q6 \
        audio_platform \
        audio_machine_msm8909 \
        audio_machine_msm8909_bg \
        audio_wglink \
        audio_wcd_core
    do
        grep -Fxq "blacklist $module" \
            "$root${sysconfdir}/modprobe.d/20-bolide-audio-autoload.conf" ||
            bolide_policy_fail \
                "audio autoload root is not blacklisted: $module"
    done
    grep -Fxq 'BOLIDE_WCNSS_PIL_COLLAPSE_FILES=' \
        "$root${sysconfdir}/bolide/subsystems.conf" ||
        bolide_policy_fail "WCNSS collapse evidence entered the default policy"
    grep -Fxq 'BOLIDE_ADSP_PIL_COLLAPSE_FILES=' \
        "$root${sysconfdir}/bolide/subsystems.conf" ||
        bolide_policy_fail "ADSP collapse evidence entered the default policy"
    if grep -Eq '/sys/bus/msm_subsys/.*/shutdown|/sys/.*/force_shutdown' \
        "$root${libexecdir}/bolide-subsystemctl"; then
        bolide_policy_fail "subsystem controller uses a force shutdown path"
    fi
    if grep -Eq '/sys/bus/msm_subsys/.*/shutdown|/sys/.*/force_shutdown' \
        "$root${libexecdir}/bolide-power-optimize"; then
        bolide_policy_fail "boot optimizer bypasses the modem lifecycle bundle"
    fi

    bolide_policy_require_absent \
        "$root${systemd}/disable-vendor-hals.service"
    bolide_policy_require_absent \
        "$root${libexecdir}/bolide-disable-vendor-hals"
    bolide_policy_require_absent \
        "$root/usr/libexec/hal-droid/system/etc/init/android.hardware.bluetooth@1.0-service.rc"
    bolide_policy_require_absent \
        "$root/usr/libexec/hal-droid/system/etc/init/android.hardware.gnss@1.0-service.rc"
    if grep -q '/sys/power/wake_unlock' \
        "$root${libexecdir}/bolide-suspend-helper"; then
        bolide_policy_fail "suspend helper still releases external wake locks"
    fi
    if grep -q 'qpnp,fg/power/wakeup' \
        "$root${libexecdir}/bolide-suspend-helper"; then
        bolide_policy_fail "suspend helper still disables fuel gauge wakeup"
    fi
    if grep -q 'dbus-monitor' \
        "$root${libexecdir}/bolide-suspend-helper"; then
        bolide_policy_fail "suspend helper still owns a permanent D-Bus monitor"
    fi
    if grep -q 'Type=simple' \
        "$root${systemd}/suspend-helper.service"; then
        bolide_policy_fail "suspend helper is no longer one-shot"
    fi
    if grep -q '^Restart=' \
        "$root${systemd}/suspend-helper.service"; then
        bolide_policy_fail "suspend helper unit must not restart itself"
    fi
    if grep -q '^Requires=.*mce\.service' \
        "$root${systemd}/suspend-helper.service"; then
        bolide_policy_fail "suspend helper must not Require MCE"
    fi
    if grep -q 'mce\.service' \
        "$root${systemd}/suspend-helper.service"; then
        bolide_policy_fail "suspend helper still depends on MCE"
    fi
    grep -Eq '^After=.*bolide-powerd\.service.*bolide-user-lifecycle-init\.service.*bolide-user-warm\.service' \
        "$root${systemd}/suspend-helper.service" ||
        bolide_policy_fail "suspend helper runs before lifecycle/warm convergence"
    grep -Eq '^Wants=.*bolide-user-lifecycle-init\.service.*bolide-user-warm\.service' \
        "$root${systemd}/suspend-helper.service" ||
        bolide_policy_fail "suspend helper is not wanted with lifecycle/warm (a warm failure must not disable suspend)"
    grep -q '^BOLIDE_NATIVE_OWNER_WAIT_SECONDS=30$' \
        "$root${sysconfdir}/bolide/suspend-policy.conf" ||
        bolide_policy_fail "native powerd/compositor wait policy is incomplete"
    readiness_line=$(grep -Fn 'if ! wait_for_compositor;' \
        "$root${libexecdir}/bolide-suspend-helper" | head -1 | cut -d: -f1)
    owner_line=$(grep -Fn 'if ! wait_for_powerd;' \
        "$root${libexecdir}/bolide-suspend-helper" | head -1 | cut -d: -f1)
    test -n "$readiness_line" && test -n "$owner_line" &&
        test "$readiness_line" -lt "$owner_line" ||
        bolide_policy_fail "native owner check does not follow compositor readiness"
    if grep -q 'mce\.service' \
        "$root${systemd}/bolide-user-lifecycle-init.service"; then
        bolide_policy_fail "lifecycle initialization still depends on MCE"
    fi
    grep -Fxq 'Wants=bolide-powerd.service' \
        "$root${systemd}/bolide-user-lifecycle-init.service" ||
        bolide_policy_fail "lifecycle initialization does not start powerd"
    grep -Eq '^After=.*bolide-powerd.service' \
        "$root${systemd}/bolide-user-lifecycle-init.service" ||
        bolide_policy_fail "lifecycle initialization precedes powerd"
    merged_lifecycle_init=$("$systemd_analyze" --root="$root" cat-config \
        systemd/system/bolide-user-lifecycle-init.service 2>/dev/null) ||
        bolide_policy_fail "offline merged lifecycle init is unavailable"
    if printf '%s\n' "$merged_lifecycle_init" | grep -q 'mce\.service'; then
        bolide_policy_fail "merged lifecycle init still depends on MCE"
    fi
    grep -q '^SystemdService=bolide-user-restore.service$' \
        "$root${datadir}/dbus-1/system-services/org.nemomobile.compositor.service" ||
        bolide_policy_fail "compositor wake no longer activates user restore"
    bolide_policy_require_absent \
        "$root${sysconfdir}/systemd/journald.conf.d/00-power.conf"

    journal="$root${sysconfdir}/systemd/journald.conf.d/99-bolide-persistent.conf"
    bolide_policy_require_file "$journal"
    grep -q '^Storage=persistent$' "$journal" ||
        bolide_policy_fail "journald is no longer persistent"
    grep -q '^SystemMaxUse=128M$' "$journal" ||
        bolide_policy_fail "journald SystemMaxUse is not bounded at 128M"
    grep -q '^MaxRetentionSec=3day$' "$journal" ||
        bolide_policy_fail "journald retention is not bounded"
    grep -q '^MaxLevelStore=warning$' "$journal" ||
        bolide_policy_fail "journald stores info-level lines (extra writes per wake)"
}

bolide_link_timed_timezone() {
    bolide_policy_require_file "${IMAGE_ROOTFS}${datadir}/tzdata-timed/zone.alias"
    bolide_policy_require_file "${IMAGE_ROOTFS}/var/lib/timed/localtime"
    ln -snf /var/lib/timed/localtime "${IMAGE_ROOTFS}${sysconfdir}/localtime"
}

ROOTFS_POSTPROCESS_COMMAND:append = " bolide_disable_mce_boot; bolide_link_timed_timezone; bolide_assert_service_policy; "
