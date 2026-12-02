# Optional radio stack: start through bolide-subsystem@bluetooth.service.
SYSTEMD_AUTO_ENABLE = "disable"

do_install:append() {
    rm -f ${D}${systemd_user_unitdir}/default.target.wants/mpris-proxy.service
    rm -f ${D}${sysconfdir}/systemd/user/default.target.wants/mpris-proxy.service
}
