SUMMARY = "BolideOS scientific calculator"
DESCRIPTION = "Calculator with a second function layer (fn), long-press alternates \
such as percent on the division key, and a pure-JS expression engine. Replaces \
asteroid-calculator."
HOMEPAGE = "https://github.com/BolideOS/bolide-calculator"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=84dcc94da3adb52b53ae4fa38fe49e5d"

SRC_URI = "git://github.com/BolideOS/bolide-calculator.git;protocol=https;branch=main"
# Pinned to a published commit so parsing needs no ls-remote. Local builds
# override the source through EXTERNALSRC (local.conf).
SRCREV = "a1a96173835a7453c25b6d14823820c3f24e1875"
PV = "0.1+git${SRCPV}"

require ../bolide-app.inc

# org.bolide.ui (UiScale) is imported at runtime by every QML file.
RDEPENDS:${PN} += "bolide-ui"
