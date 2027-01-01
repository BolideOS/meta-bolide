FILESEXTRAPATHS:prepend := "${THISDIR}/asteroid-accessibility:"
SRC_URI:append = " file://asteroid-alarmclock-accessible-ui.patch file://asteroid-alarmclock-wallpaper-backdrop.patch file://asteroid-alarmclock-quiet-chime.patch file://asteroid-alarmclock-modal-presenter.patch file://asteroid-alarmclock-edit-and-picker.patch file://asteroid-alarmclock-app-backdrop.patch file://asteroid-alarmclock-delete-undo.patch file://asteroid-alarmclock-one-page-swipe.patch file://asteroid-alarmclock-clear-days.patch file://asteroid-alarmclock-theme-colors.patch"
RDEPENDS:${PN} += "bolide-ui"
inherit bolide-qtcomponents-launcher
