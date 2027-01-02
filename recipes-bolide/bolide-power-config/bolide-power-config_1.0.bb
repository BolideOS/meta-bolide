SUMMARY = "BolideOS Power Configuration"
DESCRIPTION = "Boot-time power optimizations and reversible subsystem \
lifecycle bundles for Beluga."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

SRC_URI = " \
    file://power-optimize.sh \
    file://bolide-power-optimize.service \
    file://bolide-hardware@.service \
    file://bolide-subsystem@.service \
    file://bolide-subsystemctl.sh \
    file://bolide-android-oneshot.sh \
    file://subsystems.conf \
    file://10-bolide-user.preset \
    file://suspend-helper.sh \
    file://suspend-helper.service \
    file://suspend-policy.conf \
    file://powerd-deps.conf \
    file://rollback-native-mce.sh \
    file://wlan-deps.conf \
    file://connman-deps.conf \
    file://wpa-supplicant-deps.conf \
    file://bluebinder-deps.conf \
    file://bluetooth-deps.conf \
    file://sensorfwd-deps.conf \
    file://pulseaudio-user-deps.conf \
    file://user-nice.conf \
    file://pulseaudio-socket-user-deps.conf \
    file://bolide-ngfd.service \
    file://com.nokia.NonGraphicFeedback1.Backend.system-service \
    file://mpris-user-deps.conf \
    file://bolide-audio-lease.sh \
    file://bolide-audio-activity.sh \
    file://bolide-bluetooth-activity.sh \
    file://bolide-wifi-activity.sh \
    file://bolide-bt-address.sh \
    file://bolide-alarm-tone.sh \
    file://bolide-alarm-tone.service \
    file://alarmpresenter-tone.conf \
    file://bolide-timed-unfreeze.sh \
    file://timed-unfreeze.conf \
    file://bolide-alarm.wav \
    file://gen-alarm-tone.py \
    file://99-power.conf \
    file://50-no-core-dumps.conf \
    file://20-bolide-audio-autoload.conf \
"

inherit bolide-systemd-safe

S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

SYSTEMD_SERVICE:${PN} = " \
    bolide-power-optimize.service \
    suspend-helper.service \
"

do_install() {
    install -d ${D}${libexecdir}
    install -m 0755 ${UNPACKDIR}/power-optimize.sh ${D}${libexecdir}/bolide-power-optimize
    install -m 0755 ${UNPACKDIR}/bolide-subsystemctl.sh ${D}${libexecdir}/bolide-subsystemctl
    install -m 0755 ${UNPACKDIR}/bolide-android-oneshot.sh ${D}${libexecdir}/bolide-android-oneshot
    install -m 0755 ${UNPACKDIR}/suspend-helper.sh ${D}${libexecdir}/bolide-suspend-helper
    install -m 0755 ${UNPACKDIR}/rollback-native-mce.sh \
        ${D}${libexecdir}/bolide-rollback-native-mce

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${UNPACKDIR}/bolide-power-optimize.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/bolide-hardware@.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/bolide-subsystem@.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${UNPACKDIR}/suspend-helper.service ${D}${systemd_system_unitdir}/

    install -d ${D}${sysconfdir}/bolide
    install -m 0644 ${UNPACKDIR}/subsystems.conf ${D}${sysconfdir}/bolide/
    install -m 0644 ${UNPACKDIR}/suspend-policy.conf ${D}${sysconfdir}/bolide/

    install -d ${D}${systemd_unitdir}/user-preset
    install -m 0644 ${UNPACKDIR}/10-bolide-user.preset \
        ${D}${systemd_unitdir}/user-preset/

    # Keep only permanent, manager-correct masks here. Optional subsystems are
    # disabled in their recipes and remain startable through the bundle units.
    install -d ${D}${sysconfdir}/systemd/system
    for svc in \
        ofono.service \
        getty@tty1.service \
        serial-getty@ttyHSL0.service \
        serial-getty@ttyMSM0.service \
        serial-getty@ttyS0.service \
        systemd-tmpfiles-clean.timer \
    ; do
        ln -sf /dev/null ${D}${sysconfdir}/systemd/system/$svc
    done

    install -d ${D}${sysconfdir}/sysctl.d
    install -m 0644 ${UNPACKDIR}/99-power.conf ${D}${sysconfdir}/sysctl.d/

    for manager in system user; do
        install -d ${D}${systemd_unitdir}/$manager.conf.d
        install -m 0644 ${UNPACKDIR}/50-no-core-dumps.conf ${D}${systemd_unitdir}/$manager.conf.d/
    done

    install -d ${D}${sysconfdir}/modprobe.d
    install -m 0644 ${UNPACKDIR}/20-bolide-audio-autoload.conf \
        ${D}${sysconfdir}/modprobe.d/

    install -d ${D}${sysconfdir}/systemd/user
    ln -sf /dev/null ${D}${sysconfdir}/systemd/user/asteroid-btsyncd.service

    install -d ${D}${systemd_system_unitdir}/bolide-powerd.service.d
    install -m 0644 ${UNPACKDIR}/powerd-deps.conf \
        ${D}${systemd_system_unitdir}/bolide-powerd.service.d/10-no-boot-radio.conf

    install -d ${D}${systemd_system_unitdir}/wlan-module-load.service.d
    install -m 0644 ${UNPACKDIR}/wlan-deps.conf \
        ${D}${systemd_system_unitdir}/wlan-module-load.service.d/10-bolide-bundle.conf

    install -d ${D}${systemd_system_unitdir}/connman.service.d
    install -m 0644 ${UNPACKDIR}/connman-deps.conf \
        ${D}${systemd_system_unitdir}/connman.service.d/10-bolide-bundle.conf

    install -d ${D}${systemd_system_unitdir}/wpa_supplicant.service.d
    install -m 0644 ${UNPACKDIR}/wpa-supplicant-deps.conf \
        ${D}${systemd_system_unitdir}/wpa_supplicant.service.d/10-bolide-bundle.conf

    install -d ${D}${systemd_system_unitdir}/bluebinder.service.d
    install -m 0644 ${UNPACKDIR}/bluebinder-deps.conf \
        ${D}${systemd_system_unitdir}/bluebinder.service.d/10-bolide-bundle.conf

    install -d ${D}${systemd_system_unitdir}/bluetooth.service.d
    install -m 0644 ${UNPACKDIR}/bluetooth-deps.conf \
        ${D}${systemd_system_unitdir}/bluetooth.service.d/10-bolide-bundle.conf

    install -d ${D}${systemd_system_unitdir}/sensorfwd.service.d
    install -m 0644 ${UNPACKDIR}/sensorfwd-deps.conf \
        ${D}${systemd_system_unitdir}/sensorfwd.service.d/10-bolide-bundle.conf

    install -d ${D}${systemd_user_unitdir}/pulseaudio.service.d
    install -m 0644 ${UNPACKDIR}/pulseaudio-user-deps.conf \
        ${D}${systemd_user_unitdir}/pulseaudio.service.d/10-bolide-hardware.conf

    install -d ${D}${systemd_user_unitdir}/pulseaudio.socket.d
    install -m 0644 ${UNPACKDIR}/pulseaudio-socket-user-deps.conf \
        ${D}${systemd_user_unitdir}/pulseaudio.socket.d/10-bolide-stop-when-unneeded.conf

    # ngfd runs as a system service activated on the system bus: haptics must
    # work with the audio bundle (ADSP + PulseAudio) stopped.
    install -m 0644 ${UNPACKDIR}/bolide-ngfd.service ${D}${systemd_system_unitdir}/
    # libngf clients never D-Bus-activate ngfd, so the session starts it.
    install -d ${D}${systemd_system_unitdir}/user@1000.service.wants
    ln -sf ../bolide-ngfd.service \
        ${D}${systemd_system_unitdir}/user@1000.service.wants/bolide-ngfd.service
    install -d ${D}${systemd_system_unitdir}/user@1000.service.d
    install -m 0644 ${UNPACKDIR}/user-nice.conf \
        ${D}${systemd_system_unitdir}/user@1000.service.d/10-bolide-nice.conf
    install -d ${D}${datadir}/dbus-1/system-services
    install -m 0644 ${UNPACKDIR}/com.nokia.NonGraphicFeedback1.Backend.system-service \
        ${D}${datadir}/dbus-1/system-services/com.nokia.NonGraphicFeedback1.Backend.service

    install -d ${D}${systemd_user_unitdir}/mpris-proxy.service.d
    install -m 0644 ${UNPACKDIR}/mpris-user-deps.conf \
        ${D}${systemd_user_unitdir}/mpris-proxy.service.d/10-bolide-hardware.conf

    # The alarm tone is a companion of alarmpresenter: it leases the audio
    # bundle from powerd only while an alarm rings (gen-alarm-tone.py is the
    # source of bolide-alarm.wav and is not installed).
    install -m 0755 ${UNPACKDIR}/bolide-audio-lease.sh ${D}${libexecdir}/bolide-audio-lease
    # Asked by powerd's lease idle watchdog: is anything really playing?
    install -m 0755 ${UNPACKDIR}/bolide-audio-activity.sh ${D}${libexecdir}/bolide-audio-activity
    # Asked by powerd's Bluetooth idle shutdown: is the radio in use?
    install -m 0755 ${UNPACKDIR}/bolide-bluetooth-activity.sh ${D}${libexecdir}/bolide-bluetooth-activity
    # Asked by powerd's Wi-Fi idle shutdown: is a network joined or shared?
    install -m 0755 ${UNPACKDIR}/bolide-wifi-activity.sh ${D}${libexecdir}/bolide-wifi-activity
    # Run before the Bluetooth HAL starts: keeps the watch's address the same.
    install -m 0755 ${UNPACKDIR}/bolide-bt-address.sh ${D}${libexecdir}/bolide-bt-address
    install -m 0755 ${UNPACKDIR}/bolide-alarm-tone.sh ${D}${libexecdir}/bolide-alarm-tone
    install -d ${D}${datadir}/sounds
    install -m 0644 ${UNPACKDIR}/bolide-alarm.wav ${D}${datadir}/sounds/bolide-alarm.wav
    install -m 0644 ${UNPACKDIR}/bolide-alarm-tone.service ${D}${systemd_user_unitdir}/
    install -d ${D}${systemd_user_unitdir}/alarmpresenter.service.d
    install -m 0644 ${UNPACKDIR}/alarmpresenter-tone.conf \
        ${D}${systemd_user_unitdir}/alarmpresenter.service.d/10-bolide-alarm-tone.conf

    # timed has no DSME here and stays frozen, so no alarm would ever fire,
    # until the startup signal arrives; emit it after every timed start.
    install -m 0755 ${UNPACKDIR}/bolide-timed-unfreeze.sh ${D}${libexecdir}/bolide-timed-unfreeze
    install -d ${D}${systemd_user_unitdir}/timed-qt5.service.d
    install -m 0644 ${UNPACKDIR}/timed-unfreeze.conf \
        ${D}${systemd_user_unitdir}/timed-qt5.service.d/10-bolide-unfreeze.conf
}

FILES:${PN} = " \
    ${libexecdir}/bolide-power-optimize \
    ${libexecdir}/bolide-subsystemctl \
    ${libexecdir}/bolide-android-oneshot \
    ${libexecdir}/bolide-suspend-helper \
    ${libexecdir}/bolide-rollback-native-mce \
    ${libexecdir}/bolide-audio-lease \
    ${libexecdir}/bolide-audio-activity \
    ${libexecdir}/bolide-bluetooth-activity \
    ${libexecdir}/bolide-wifi-activity \
    ${libexecdir}/bolide-bt-address \
    ${libexecdir}/bolide-alarm-tone \
    ${libexecdir}/bolide-timed-unfreeze \
    ${datadir}/sounds/bolide-alarm.wav \
    ${systemd_user_unitdir}/bolide-alarm-tone.service \
    ${systemd_user_unitdir}/alarmpresenter.service.d/ \
    ${systemd_user_unitdir}/timed-qt5.service.d/ \
    ${systemd_system_unitdir}/bolide-power-optimize.service \
    ${systemd_system_unitdir}/bolide-hardware@.service \
    ${systemd_system_unitdir}/bolide-subsystem@.service \
    ${systemd_system_unitdir}/suspend-helper.service \
    ${systemd_system_unitdir}/bolide-ngfd.service \
    ${systemd_system_unitdir}/user@1000.service.wants/bolide-ngfd.service \
    ${systemd_system_unitdir}/user@1000.service.d/ \
    ${datadir}/dbus-1/system-services/com.nokia.NonGraphicFeedback1.Backend.service \
    ${systemd_system_unitdir}/bolide-powerd.service.d/ \
    ${systemd_system_unitdir}/wlan-module-load.service.d/ \
    ${systemd_system_unitdir}/connman.service.d/ \
    ${systemd_system_unitdir}/wpa_supplicant.service.d/ \
    ${systemd_system_unitdir}/bluebinder.service.d/ \
    ${systemd_system_unitdir}/bluetooth.service.d/ \
    ${systemd_system_unitdir}/sensorfwd.service.d/ \
    ${systemd_user_unitdir}/pulseaudio.service.d/ \
    ${systemd_user_unitdir}/pulseaudio.socket.d/ \
    ${systemd_user_unitdir}/mpris-proxy.service.d/ \
    ${sysconfdir}/bolide/ \
    ${sysconfdir}/sysctl.d/99-power.conf \
    ${sysconfdir}/modprobe.d/20-bolide-audio-autoload.conf \
    ${sysconfdir}/systemd/system/ \
    ${sysconfdir}/systemd/user/ \
    ${systemd_unitdir}/user-preset/ \
    ${systemd_unitdir}/system.conf.d/ \
    ${systemd_unitdir}/user.conf.d/ \
"

CONFFILES:${PN} = " \
    ${sysconfdir}/bolide/subsystems.conf \
    ${sysconfdir}/bolide/suspend-policy.conf \
    ${sysconfdir}/modprobe.d/20-bolide-audio-autoload.conf \
"

RDEPENDS:${PN} = "systemd dbus"
