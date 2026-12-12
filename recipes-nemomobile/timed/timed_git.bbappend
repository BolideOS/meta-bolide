RDEPENDS:${PN} += "tzdata-timed"

do_install:append() {
    install -g sailfish-datetime -m 2775 -d ${D}/var/lib/timed/
}

pkg_postinst:${PN}:append() {
    chgrp sailfish-datetime "$D/var/lib/timed"
    chmod 2775 "$D/var/lib/timed"
}
