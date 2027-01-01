SUMMARY = "BolideOS speech to text"
DESCRIPTION = "Writes down one spoken phrase for the keyboard's microphone \
key, entirely on the watch. Started on demand over D-Bus; nothing listens or \
stays in memory in between."
HOMEPAGE = "https://github.com/KonTy/meta-bolide"
LICENSE = "GPL-3.0-only & MIT & CC-BY-4.0"
LICENSE:${PN} = "GPL-3.0-only & MIT"
LICENSE:${PN}-model = "CC-BY-4.0"
LIC_FILES_CHKSUM = "\
    file://${COMMON_LICENSE_DIR}/GPL-3.0-only;md5=c79ff39f19dfec6d293b95dea7b07891 \
    file://${COMMON_LICENSE_DIR}/CC-BY-4.0;md5=9b33bbd06fb58995fb0e299cd38d1838 \
    file://transcribe.cpp/LICENSE;md5=44ea1452254ba93bc1ac383676a080fa \
    file://transcribe.cpp/THIRD-PARTY-LICENSES.md;md5=129e89f5b3bee5e43e52374e219d2372 \
"

# NVIDIA Parakeet 110M as converted for the engine. The revision pins the file.
MODEL_URI = "https://huggingface.co/handy-computer/parakeet-tdt_ctc-110m-gguf/resolve/1c3f0d5378fdd358905cc410a93ed9e64f52d170"

SRC_URI = " \
    git://github.com/handy-computer/transcribe.cpp.git;protocol=https;branch=main;destsuffix=transcribe.cpp \
    ${MODEL_URI}/parakeet-tdt_ctc-110m-Q4_K_M.gguf;name=model \
    ${MODEL_URI}/NOTICE;name=notice;downloadfilename=parakeet-tdt_ctc-110m-NOTICE \
    file://engine/0001-ggml-cpu-ARMv7-NEON-dot-products.patch;patchdir=transcribe.cpp \
    file://engine/0002-parakeet-stop-the-encoder-when-asked.patch;patchdir=transcribe.cpp \
    file://CMakeLists.txt \
    file://data \
    file://qml \
    file://src \
    file://tests \
"
SRCREV = "fcdf11ce393741db1bf7a84c9d3b6d74c6684866"
SRC_URI[model.sha256sum] = "486414fd90185a8c8a4ced7c123cfb133ff4f7958426c6b8bd9049946b56b448"
SRC_URI[notice.sha256sum] = "c8adba97ba3c25562e26996c50ec5161e86869630ac0beb284897b016c46ecad"

S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

DEPENDS = "pulseaudio"
RDEPENDS:${PN} = "${PN}-model nemo-qml-plugin-dbus"

inherit cmake_qt5 pkgconfig

EXTRA_OECMAKE += "-DCMAKE_BUILD_TYPE=Release -DGGML_NATIVE=OFF -DFETCHCONTENT_FULLY_DISCONNECTED=ON"

# The engine is all arithmetic: without these the compiler leaves the vector
# unit's fused multiply-add, half floats and float vectors unused.
ENGINE_FLAGS = "-O3"
ENGINE_FLAGS:beluga = "-O3 -mcpu=cortex-a7 -mfpu=neon-vfpv4 -mfp16-format=ieee -funsafe-math-optimizations"
CFLAGS:append = " ${ENGINE_FLAGS}"
CXXFLAGS:append = " ${ENGINE_FLAGS}"
OECMAKE_TARGET_COMPILE = "bolide-dictation-service"

do_install:append() {
    install -D -m 0644 ${UNPACKDIR}/parakeet-tdt_ctc-110m-Q4_K_M.gguf ${D}${datadir}/bolide-dictation/model.gguf
    install -m 0644 ${UNPACKDIR}/parakeet-tdt_ctc-110m-NOTICE ${D}${datadir}/bolide-dictation/model.NOTICE

    # The shell looks for its modules here; bolide-ui is linked the same way.
    install -d ${D}${libdir}/qt5/qml/org/bolide
    ln -sfn /usr/lib/qml/org/bolide/dictation ${D}${libdir}/qt5/qml/org/bolide/dictation
}

# The model is 86 MB and never changes with the service.
PACKAGES =+ "${PN}-model"
SUMMARY:${PN}-model = "Speech model of ${PN} (English, NVIDIA Parakeet 110M)"
FILES:${PN}-model = "${datadir}/bolide-dictation"

FILES:${PN} += " \
    ${systemd_user_unitdir} \
    ${datadir}/dbus-1/services \
    ${libdir}/qml/org/bolide/dictation \
    ${libdir}/qt5/qml/org/bolide/dictation \
"
