FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-hrm-accessible-ui.patch file://asteroid-hrm-fewer-repaints.patch file://asteroid-hrm-screen-hold-limit.patch file://asteroid-hrm-theme-colors.patch"
RDEPENDS:${PN} += "bolide-ui"
inherit bolide-qtcomponents-launcher
