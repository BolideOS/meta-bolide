SUMMARY = "Beluga BAND mode helpers"
DESCRIPTION = "Root helpers bolide-powerd starts to hand the watch to the \
sensor-hub MCU with the application processor powered off, and to bring the \
MCU back to normal mode on the next boot."
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891"

# Depends on the Beluga sensor hub, panel, PMIC RTC and vendor daemon.
COMPATIBLE_MACHINE = "^beluga$"

SRC_URI = " \
    file://bolide-band-enter \
    file://bolide-band-exit \
    file://bolide-band-enter.service \
    file://bolide-band-exit.service \
    file://bolide-band.conf \
    file://bolide_rtc_alarm.c \
"

S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

inherit bolide-systemd-safe

# bolide-band-enter.service is started on demand and is never enabled.
SYSTEMD_SERVICE:${PN} = "bolide-band-exit.service"

FILES:${PN} += " \
    ${systemd_system_unitdir}/bolide-band-enter.service \
    ${nonarch_libdir}/tmpfiles.d/bolide-band.conf \
    ${localstatedir}/lib/bolide-power-saver \
"

# bolide-band-enter pins the hashes of the RTC helper and the exit hook, so
# neither file may change after do_install.
INHIBIT_PACKAGE_STRIP = "1"
INHIBIT_PACKAGE_DEBUG_SPLIT = "1"

do_compile() {
    ${CC} ${CFLAGS} ${LDFLAGS} -o ${B}/bolide-rtc-alarm ${UNPACKDIR}/bolide_rtc_alarm.c
    ${STRIP} ${B}/bolide-rtc-alarm
}

do_install() {
    install -D -m 0755 ${B}/bolide-rtc-alarm ${D}${libexecdir}/bolide-rtc-alarm
    install -D -m 0755 ${UNPACKDIR}/bolide-band-exit ${D}${libexecdir}/bolide-band-exit
    install -D -m 0755 ${UNPACKDIR}/bolide-band-enter ${D}${libexecdir}/bolide-band-enter

    helper_sha=$(sha256sum ${D}${libexecdir}/bolide-rtc-alarm | cut -d' ' -f1)
    hook_sha=$(sha256sum ${D}${libexecdir}/bolide-band-exit | cut -d' ' -f1)
    sed -i -e "s/@HELPER_SHA@/$helper_sha/" -e "s/@HOOK_SHA@/$hook_sha/" \
        ${D}${libexecdir}/bolide-band-enter

    install -D -m 0644 ${UNPACKDIR}/bolide-band-enter.service \
        ${D}${systemd_system_unitdir}/bolide-band-enter.service
    install -D -m 0644 ${UNPACKDIR}/bolide-band-exit.service \
        ${D}${systemd_system_unitdir}/bolide-band-exit.service
    install -D -m 0644 ${UNPACKDIR}/bolide-band.conf \
        ${D}${nonarch_libdir}/tmpfiles.d/bolide-band.conf

    # The enter unit opens its append: log here before ExecStart, and tmpfiles
    # only runs at boot: shipping the directory makes a live opkg install work.
    install -d -m 0755 ${D}${localstatedir}/lib/bolide-power-saver
}
