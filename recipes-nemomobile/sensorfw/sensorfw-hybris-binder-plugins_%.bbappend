FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI:append:beluga = " \
    file://0008-sensorfw-log-beluga-step-capability.patch \
    file://0009-sensorfw-log-beluga-step-screen-transition.patch \
"
