do_install:append() {
    rm -f ${D}${systemd_user_unitdir}/default.target.wants/ngfd.service
}
