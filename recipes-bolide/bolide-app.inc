# Shared include for BolideOS app recipes
# Similar to asteroid-app.inc but for bolide-* packages

PR = "r1"
S = "${WORKDIR}/git"
inherit cmake_qt5

DEPENDS += "qml-asteroid asteroid-generate-desktop-native qttools-native qtdeclarative-native"
FILES:${PN} += "/usr/share/translations/ ${libdir}/${PN}.so"
