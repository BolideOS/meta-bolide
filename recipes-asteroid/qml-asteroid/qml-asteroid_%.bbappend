FILESEXTRAPATHS:prepend := "${THISDIR}/qml-asteroid:"
SRC_URI:append = " \
    file://0001-accessible-ui-scale.patch \
    file://0002-Application-draw-a-static-background.patch \
    file://0003-controls-follow-the-theme.patch \
"

RDEPENDS:${PN} += "bolide-ui"

