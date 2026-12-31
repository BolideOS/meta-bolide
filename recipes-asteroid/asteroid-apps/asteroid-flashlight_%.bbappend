FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-flashlight-keep-brightness.patch"
# Launch through the preloaded qtcomponents-qt5 booster.
inherit bolide-qtcomponents-launcher
