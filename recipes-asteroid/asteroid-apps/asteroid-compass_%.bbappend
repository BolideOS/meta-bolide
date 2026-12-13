FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-compass-accessible-ui.patch"
RDEPENDS:${PN} += "bolide-ui"
inherit bolide-qtcomponents-launcher
