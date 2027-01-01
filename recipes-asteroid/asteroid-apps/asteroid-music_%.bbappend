FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-music-accessible-ui.patch file://asteroid-music-theme-colors.patch"
RDEPENDS:${PN} += "bolide-ui"
inherit bolide-qtcomponents-launcher
