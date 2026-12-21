FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-alarmclock-accessible-ui.patch file://asteroid-alarmclock-wallpaper-backdrop.patch file://asteroid-alarmclock-quiet-chime.patch file://asteroid-alarmclock-modal-presenter.patch"
RDEPENDS:${PN} += "bolide-ui"
inherit bolide-qtcomponents-launcher
