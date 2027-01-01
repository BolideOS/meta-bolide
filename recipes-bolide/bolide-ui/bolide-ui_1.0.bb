SUMMARY = "Shared themes, adaptive UI scale contract, keyboard and wallpaper backdrop for BolideOS QML apps"
DESCRIPTION = "Provides the org.bolide.ui 1.0 QML module: persisted text, control, and font preferences, the on-screen keyboard and the wallpaper backdrop; and org.bolide.theme 1.0: the colours of the theme chosen in Settings."
# The word list of the keyboard (KeyboardWords.js) is CC-BY-SA-4.0.
LICENSE = "MIT & CC-BY-SA-4.0"
LIC_FILES_CHKSUM = "file://${COREBASE}/meta/COPYING.MIT;md5=3da9cfbcb788c80a0384361b4de20420"

FILESEXTRAPATHS:prepend := "${THISDIR}:"

SRC_URI = " \
    file://qmldir \
    file://UiScale.qml \
    file://Keyboard.qml \
    file://KeyboardState.qml \
    file://KeyboardVoice.qml \
    file://KeyboardWords.qml \
    file://KeyboardWords.js \
    file://keyboard-backspace.svg \
    file://keyboard-microphone.svg \
    file://keyboard-shift.svg \
    file://keyboard-shift-on.svg \
    file://keyboard-shift-lock.svg \
    file://WallpaperBackdrop.qml \
    file://theme/qmldir \
    file://theme/Theme.qml \
    file://theme/AppColors.qml \
"

S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

RDEPENDS:${PN} += " \
    nemo-qml-plugin-configuration \
    qtdeclarative-qmlplugins \
    qtsvg-plugins \
"

do_install() {
    module_dir="${D}${libdir}/qml/org/bolide/ui"
    theme_dir="${D}${libdir}/qml/org/bolide/theme"
    compat_dir="${D}${libdir}/qt5/qml/org/bolide"

    install -d "$module_dir"
    for file in qmldir UiScale.qml WallpaperBackdrop.qml Keyboard.qml \
            KeyboardState.qml KeyboardVoice.qml KeyboardWords.qml \
            KeyboardWords.js keyboard-backspace.svg keyboard-microphone.svg \
            keyboard-shift.svg keyboard-shift-on.svg keyboard-shift-lock.svg; do
        install -m 0644 ${UNPACKDIR}/$file "$module_dir/"
    done

    install -d "$theme_dir"
    for file in qmldir Theme.qml AppColors.qml; do
        install -m 0644 ${UNPACKDIR}/theme/$file "$theme_dir/"
    done

    install -d "$compat_dir"
    ln -sfn /usr/lib/qml/org/bolide/ui "$compat_dir/ui"
    ln -sfn /usr/lib/qml/org/bolide/theme "$compat_dir/theme"
}

FILES:${PN} = " \
    ${libdir}/qml/org/bolide/ui/ \
    ${libdir}/qml/org/bolide/theme/ \
    ${libdir}/qt5/qml/org/bolide/ui \
    ${libdir}/qt5/qml/org/bolide/theme \
"

