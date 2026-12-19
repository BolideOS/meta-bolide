FILESEXTRAPATHS:prepend:beluga := "${THISDIR}/android-init:"

# Upstream sets no TimeoutStopSec, so every reboot/poweroff stalls 90 s in
# final-sigterm. Cap it so BAND handoff and reboots are ~85 s faster.
SRC_URI:append:beluga = " file://10-bolide-stop.conf"

do_install:append:beluga() {
    install -d ${D}${systemd_system_unitdir}/android-init.service.d
    install -m 0644 ${UNPACKDIR}/10-bolide-stop.conf ${D}${systemd_system_unitdir}/android-init.service.d/10-bolide-stop.conf
}
