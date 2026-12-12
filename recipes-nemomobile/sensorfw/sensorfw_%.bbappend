FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRC_URI += " \
    file://0007-publish-fresh-health-events.patch \
    file://0011-sensorfw-publish-step-counter-signal.patch \
"

do_install:append() {
    rm -f ${D}${systemd_system_unitdir}/multi-user.target.wants/sensorfwd.service
}
