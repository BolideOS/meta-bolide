FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-flashlight-keep-brightness.patch file://asteroid-flashlight-theme-colors.patch"
RDEPENDS:${PN} += "bolide-ui"
# Launch through the preloaded qtcomponents-qt5 booster.
inherit bolide-qtcomponents-launcher
