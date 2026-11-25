FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-calculator-accessible-ui.patch"
RDEPENDS:${PN} += "bolide-ui"
