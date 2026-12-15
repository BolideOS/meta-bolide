SUMMARY = "Shared adaptive UI scale contract and wallpaper backdrop for BolideOS QML apps"
DESCRIPTION = "Provides the org.bolide.ui 1.0 QML module and persisted text, control, and font preferences, and the wallpaper backdrop."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

SRC_URI = " \
    file://qmldir \
    file://UiScale.qml \
    file://WallpaperBackdrop.qml \
"

S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

RDEPENDS:${PN} += "nemo-qml-plugin-configuration qtdeclarative-qmlplugins"

do_install() {
    module_dir="${D}${libdir}/qml/org/bolide/ui"
    compat_dir="${D}${libdir}/qt5/qml/org/bolide"

    install -d "$module_dir"
    install -m 0644 ${UNPACKDIR}/qmldir "$module_dir/"
    install -m 0644 ${UNPACKDIR}/UiScale.qml "$module_dir/"
    install -m 0644 ${UNPACKDIR}/WallpaperBackdrop.qml "$module_dir/"

    install -d "$compat_dir"
    ln -sfn /usr/lib/qml/org/bolide/ui "$compat_dir/ui"
}

FILES:${PN} = " \
    ${libdir}/qml/org/bolide/ui/ \
    ${libdir}/qt5/qml/org/bolide/ui \
"

