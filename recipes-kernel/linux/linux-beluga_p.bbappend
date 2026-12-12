FILESEXTRAPATHS:prepend := "${THISDIR}/linux-beluga:"

# Kernel source: a local bare repository holding the vendor mr2 tip
# (1842042ff351) merged with linux-stable v4.9.337, an Android-common binder
# overlay and a reviewed set of Qualcomm CAF security fixes. See
# KERNEL_MODERNIZATION.md. The repository is kept inside the build mount so the
# container can fetch it without network access. Do not use AUTOREV: the commit
# below is the only reviewed state.
BOLIDE_KERNEL_GIT := "${@os.path.normpath(d.getVar('THISDIR') + '/../../../kernel-src/linux-beluga-4.9.337.git')}"
BOLIDE_KERNEL_BRANCH = "bolide-4.9.337"
SRC_URI:remove = "git://android.googlesource.com/kernel/msm;branch=android-msm-beluga-4.9-pie-wear-mr2;protocol=https"
SRC_URI:prepend = "git://${BOLIDE_KERNEL_GIT};protocol=file;branch=${BOLIDE_KERNEL_BRANCH} "
SRCREV = "ef22e1693a1912f5a6bb8432bce20cf8274b8260"

# Already contained in linux-stable 4.9.y (scripts/dtc YYLOC fix).
SRC_URI:remove = "file://0001-scripts-dtc-Remove-redundant-YYLOC-global-declaratio.patch"

SRC_URI:append = " \
    file://power-optimize.cfg \
    file://pstore-console.cfg \
    file://verify-power-config.sh \
    file://verify-power-source.sh \
    file://qualify-ffs-bus-suspend.cfg \
    file://production-ffs-bus-suspend.cfg \
    file://0025-fuel-gauge-handle-scalar-cycle-count.patch \
    file://0026-fuel-gauge-skip-unused-ima-ready-irq.patch \
    file://0027-usb-f_fs-release-autopm-on-bus-suspend.patch \
    file://0028-gpu-fix-beluga-power-level-order.patch \
    file://0029-beluga-demote-per-wake-resume-prints.patch \
    file://0030-suspend-add-sync-min-interval.patch \
    file://0031-soc-qcom-early-random-avoid-kthread-helper.patch \
    file://0032-android-binder-refuse-sec-ctx-without-lsm.patch \
    file://0033-dts-beluga-wcnss-ipc-router-no-pil-reference.patch \
    file://0034-soc-qcom-subsystem-restart-register-offline.patch \
    file://0035-mmc-quiet-generic-cmd6-timeout-notice.patch \
"

BELUGA_POWER_CONFIG = "${UNPACKDIR}/power-optimize.cfg"
BELUGA_PSTORE_CONFIG = "${UNPACKDIR}/pstore-console.cfg"
BELUGA_POWER_CONFIG_CHECK = "${UNPACKDIR}/verify-power-config.sh"
BELUGA_POWER_SOURCE_CHECK = "${UNPACKDIR}/verify-power-source.sh"
BELUGA_TOUCH_POWER_PATCH = "${UNPACKDIR}/0024-cyttsp5-serialize-easy-wake-policy.patch"
BELUGA_FUEL_GAUGE_CYCLE_PATCH = "${UNPACKDIR}/0025-fuel-gauge-handle-scalar-cycle-count.patch"
BELUGA_FUEL_GAUGE_IMA_PATCH = "${UNPACKDIR}/0026-fuel-gauge-skip-unused-ima-ready-irq.patch"
# Production default is off. A deliberate qualification build sets this to "1";
# the verifier then requires the option =y, otherwise it requires it unset.
BOLIDE_QUALIFY_FFS_BUS_SUSPEND ?= "0"
BELUGA_QUALIFY_FFS_CONFIG = "${UNPACKDIR}/qualify-ffs-bus-suspend.cfg"
BELUGA_PRODUCTION_FFS_CONFIG = "${UNPACKDIR}/production-ffs-bus-suspend.cfg"
BELUGA_USB_FFS_AUTOPM_PATCH = "${UNPACKDIR}/0027-usb-f_fs-release-autopm-on-bus-suspend.patch"

# linux.inc resolves oldconfig before this hook. Merge the fragment explicitly,
# resolve Kconfig again, then let the validation task reject any requested
# value that was silently dropped because of a dependency or invalid choice.
#
# The final config check can also be invoked directly:
#   bitbake linux-beluga -c validate_beluga_power_config
do_configure:append() {
    if [ ! -r "${BELUGA_POWER_CONFIG}" ]; then
        bbfatal "Missing Beluga kernel power fragment: ${BELUGA_POWER_CONFIG}"
    fi

    bbnote "Merging Beluga kernel power fragment into ${B}/.config"
    if ! KCONFIG_CONFIG="${B}/.config" \
            sh "${S}/scripts/kconfig/merge_config.sh" -m -O "${B}" \
            "${B}/.config" "${BELUGA_POWER_CONFIG}" "${BELUGA_PSTORE_CONFIG}"; then
        bbfatal "Failed to merge ${BELUGA_POWER_CONFIG} and ${BELUGA_PSTORE_CONFIG}"
    fi

    # ${B}/.config persists across builds, so always merge an explicit value:
    # the qualification fragment (=y) or the production reset (not set).
    if [ "${BOLIDE_QUALIFY_FFS_BUS_SUSPEND}" = "1" ]; then
        bbwarn "QUALIFICATION BUILD: FunctionFS bus-suspend release enabled"
        FFS_FRAGMENT="${BELUGA_QUALIFY_FFS_CONFIG}"
    else
        FFS_FRAGMENT="${BELUGA_PRODUCTION_FFS_CONFIG}"
    fi
    if ! KCONFIG_CONFIG="${B}/.config" \
            sh "${S}/scripts/kconfig/merge_config.sh" -m -O "${B}" \
            "${B}/.config" "${FFS_FRAGMENT}"; then
        bbfatal "Failed to merge ${FFS_FRAGMENT}"
    fi

    if ! oe_runmake -C "${S}" O="${B}" olddefconfig; then
        bbfatal "Failed to resolve the merged Beluga kernel configuration"
    fi
}

do_validate_beluga_power_config() {
    bbnote "Validating conservative Beluga power and safety config symbols"
    if ! sh "${BELUGA_POWER_CONFIG_CHECK}" "${B}/.config" \
            ${@'--qualify-ffs-suspend' if d.getVar('BOLIDE_QUALIFY_FFS_BUS_SUSPEND') == '1' else ''}; then
        bbfatal "Merged Beluga kernel configuration failed power policy validation"
    fi
    if ! sh "${BELUGA_POWER_SOURCE_CHECK}" "${S}" \
            "${BELUGA_TOUCH_POWER_PATCH}" \
            "${BELUGA_FUEL_GAUGE_CYCLE_PATCH}" \
            "${BELUGA_FUEL_GAUGE_IMA_PATCH}" \
            "${BELUGA_USB_FFS_AUTOPM_PATCH}"; then
        bbfatal "Beluga kernel source is missing power candidate guards"
    fi
}

addtask validate_beluga_power_config after do_configure before do_compile
