FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-hrm-accessible-ui.patch file://asteroid-hrm-fewer-repaints.patch"
RDEPENDS:${PN} += "bolide-ui"
inherit bolide-qtcomponents-launcher
