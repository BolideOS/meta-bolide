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
    file://pulseaudio-socket-user-deps.conf \
    file://ngfd-user-deps.conf \
    file://mpris-user-deps.conf \
    file://99-power.conf \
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

    install -d ${D}${systemd_user_unitdir}/ngfd.service.d
    install -m 0644 ${UNPACKDIR}/ngfd-user-deps.conf \
        ${D}${systemd_user_unitdir}/ngfd.service.d/10-bolide-hardware.conf

    install -d ${D}${systemd_user_unitdir}/mpris-proxy.service.d
    install -m 0644 ${UNPACKDIR}/mpris-user-deps.conf \
        ${D}${systemd_user_unitdir}/mpris-proxy.service.d/10-bolide-hardware.conf

}

FILES:${PN} = " \
    ${libexecdir}/bolide-power-optimize \
    ${libexecdir}/bolide-subsystemctl \
    ${libexecdir}/bolide-android-oneshot \
    ${libexecdir}/bolide-suspend-helper \
    ${libexecdir}/bolide-rollback-native-mce \
    ${systemd_system_unitdir}/bolide-power-optimize.service \
    ${systemd_system_unitdir}/bolide-hardware@.service \
    ${systemd_system_unitdir}/bolide-subsystem@.service \
    ${systemd_system_unitdir}/suspend-helper.service \
    ${systemd_system_unitdir}/bolide-powerd.service.d/ \
    ${systemd_system_unitdir}/wlan-module-load.service.d/ \
    ${systemd_system_unitdir}/connman.service.d/ \
    ${systemd_system_unitdir}/wpa_supplicant.service.d/ \
    ${systemd_system_unitdir}/bluebinder.service.d/ \
    ${systemd_system_unitdir}/bluetooth.service.d/ \
    ${systemd_system_unitdir}/sensorfwd.service.d/ \
    ${systemd_user_unitdir}/pulseaudio.service.d/ \
    ${systemd_user_unitdir}/pulseaudio.socket.d/ \
    ${systemd_user_unitdir}/ngfd.service.d/ \
    ${systemd_user_unitdir}/mpris-proxy.service.d/ \
    ${sysconfdir}/bolide/ \
    ${sysconfdir}/sysctl.d/99-power.conf \
    ${sysconfdir}/modprobe.d/20-bolide-audio-autoload.conf \
    ${sysconfdir}/systemd/system/ \
    ${sysconfdir}/systemd/user/ \
    ${systemd_unitdir}/user-preset/ \
"

CONFFILES:${PN} = " \
    ${sysconfdir}/bolide/subsystems.conf \
    ${sysconfdir}/bolide/suspend-policy.conf \
    ${sysconfdir}/modprobe.d/20-bolide-audio-autoload.conf \
"

RDEPENDS:${PN} = "systemd dbus"
