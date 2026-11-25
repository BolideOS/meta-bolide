SUMMARY = "BolideOS user-manager lifecycle policy"
DESCRIPTION = "Preserves normal AsteroidOS first boot and gates user@1000 \
shutdown behind an explicit, lease-protected Week idle transaction."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

SRC_URI = " \
    file://bolide-user-lifecyclectl.sh \
    file://bolide-user-lifecycle-init.service \
    file://bolide-user-policy.path \
    file://bolide-user-policy.service \
    file://bolide-user-restore.service \
    file://bolide-user-warm.service \
    file://org.nemomobile.compositor.service \
    file://bolide-user-lifecycle.conf \
    file://user-lifecycle.conf \
"

inherit systemd

systemd_prerm() {
if type systemctl >/dev/null 2>/dev/null; then
	if [ -z "$D" ] && systemctl >/dev/null 2>/dev/null; then
		for unit in bolide-user-lifecycle-init.service \
		            bolide-user-policy.path \
		            bolide-user-warm.service; do
			if ! systemctl stop "$unit"; then
				printf 'WARNING: %s is busy during package replacement\n' \
					"$unit" >&2
			fi
		done
		systemctl disable bolide-user-lifecycle-init.service \
			bolide-user-policy.path \
			bolide-user-warm.service
	fi
fi
}

S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

SYSTEMD_SERVICE:${PN} = " \
    bolide-user-lifecycle-init.service \
    bolide-user-policy.path \
    bolide-user-warm.service \
"

do_install() {
    install -D -m 0755 ${UNPACKDIR}/bolide-user-lifecyclectl.sh \
        ${D}${libexecdir}/bolide-user-lifecyclectl

    install -d ${D}${systemd_system_unitdir}
    for unit in \
        bolide-user-lifecycle-init.service \
        bolide-user-policy.path \
        bolide-user-policy.service \
        bolide-user-restore.service \
        bolide-user-warm.service
    do
        install -m 0644 ${UNPACKDIR}/$unit ${D}${systemd_system_unitdir}/
    done

    install -D -m 0644 ${UNPACKDIR}/org.nemomobile.compositor.service \
        ${D}${datadir}/dbus-1/system-services/org.nemomobile.compositor.service
    install -D -m 0644 ${UNPACKDIR}/bolide-user-lifecycle.conf \
        ${D}${sysconfdir}/dbus-1/system.d/bolide-user-lifecycle.conf
    install -D -m 0644 ${UNPACKDIR}/user-lifecycle.conf \
        ${D}${sysconfdir}/bolide/user-lifecycle.conf

    install -d ${D}${localstatedir}/lib/bolide/user-lifecycle
}

FILES:${PN} = " \
    ${libexecdir}/bolide-user-lifecyclectl \
    ${systemd_system_unitdir}/bolide-user-*.service \
    ${systemd_system_unitdir}/bolide-user-policy.path \
    ${datadir}/dbus-1/system-services/org.nemomobile.compositor.service \
    ${sysconfdir}/dbus-1/system.d/bolide-user-lifecycle.conf \
    ${sysconfdir}/bolide/user-lifecycle.conf \
    ${localstatedir}/lib/bolide/user-lifecycle \
"

CONFFILES:${PN} = "${sysconfdir}/bolide/user-lifecycle.conf"
RDEPENDS:${PN} = "systemd dbus util-linux-flock"
