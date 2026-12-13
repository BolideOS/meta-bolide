SUMMARY = "BolideOS calendar"
DESCRIPTION = "Calendar with Up Next, List and Day modes, an add/edit form with \
recurrence and a detail view. Stores events in the shared mkcal store through \
nemo-qml-plugin-calendar. Replaces asteroid-calendar."
HOMEPAGE = "https://github.com/BolideOS/bolide-calendar"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=84dcc94da3adb52b53ae4fa38fe49e5d"

SRC_URI = "git://github.com/BolideOS/bolide-calendar.git;protocol=https;branch=main"
# Pinned to a published commit so parsing needs no ls-remote. Local builds
# override the source through EXTERNALSRC (local.conf).
SRCREV = "1507bbd26454aba54cdc52b67f7532d80c1e8956"
PV = "0.1+git${SRCPV}"

require ../bolide-app.inc

# org.bolide.ui (UiScale) is imported at runtime by every QML file;
# org.nemomobile.calendar provides AgendaModel and the event modification API
# and brings calendardataservice.
RDEPENDS:${PN} += "bolide-ui nemo-qml-plugin-calendar"
