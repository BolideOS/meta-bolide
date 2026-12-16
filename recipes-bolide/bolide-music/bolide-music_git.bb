SUMMARY = "BolideOS music player"
DESCRIPTION = "Local music player for a small-storage watch: a quota-limited library in \
~/Music, playback on the watch speaker or a paired Bluetooth speaker, a Wi-Fi \
upload page for adding and deleting songs from a browser, and a host tool \
(bolide-music-push) that converts songs to a small MP3 before copying them."
HOMEPAGE = "https://github.com/BolideOS/bolide-music"
LICENSE = "GPL-3.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=84dcc94da3adb52b53ae4fa38fe49e5d"

# Not published yet: local builds use EXTERNALSRC (local.conf). Replace the
# SRCREV with the published commit when the repository is pushed.
SRC_URI = "git://github.com/BolideOS/bolide-music.git;protocol=https;branch=main"
SRCREV = "0000000000000000000000000000000000000000"
PV = "0.1+git${SRCPV}"

require ../bolide-app.inc

# org.bolide.ui (UiScale) is imported at runtime by every QML file;
# bolide-powerd grants the audio lease that keeps PulseAudio and the Bluetooth
# link alive while playing. The playback service (bolide-music-service) decodes
# with QtMultimedia, whose GStreamer media-service plugin is in
# qtmultimedia-plugins.
DEPENDS += "qtmultimedia"
RDEPENDS:${PN} += "bolide-ui bolide-powerd qtmultimedia qtmultimedia-plugins"

# The service is started by the session bus on demand and never enabled at
# boot, so no unit symlink is created.
FILES:${PN} += "${prefix}/lib/systemd/user/bolide-music.service \
    ${datadir}/dbus-1/services/org.bolideos.Music.service"
