FILESEXTRAPATHS:prepend := "${THISDIR}/qml-asteroid:"
SRC_URI:append = " file://0001-accessible-ui-scale.patch"

RDEPENDS:${PN} += "bolide-ui"

