FILESEXTRAPATHS:prepend := "${THISDIR}/geoclue-provider-hybris-binder:"

SRC_URI:append = " file://10-bolide-hardware.conf"

do_install:append() {
    install -D -m 0644 ${UNPACKDIR}/10-bolide-hardware.conf \
        ${D}${systemd_user_unitdir}/geoclue-providers-hybris.service.d/10-bolide-hardware.conf
}

FILES:${PN} += "${systemd_user_unitdir}/geoclue-providers-hybris.service.d/"
