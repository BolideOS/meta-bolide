FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-calendar-accessible-ui.patch"
RDEPENDS:${PN} += "bolide-ui"
