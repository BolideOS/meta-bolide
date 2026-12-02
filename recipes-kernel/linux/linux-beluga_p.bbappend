FILESEXTRAPATHS:prepend := "${THISDIR}/linux-beluga:"

SRC_URI:append = " \
    file://power-optimize.cfg \
    file://verify-power-config.sh \
    file://verify-power-source.sh \
    file://0025-fuel-gauge-handle-scalar-cycle-count.patch \
    file://0026-fuel-gauge-skip-unused-ima-ready-irq.patch \
"

BELUGA_POWER_CONFIG = "${UNPACKDIR}/power-optimize.cfg"
BELUGA_POWER_CONFIG_CHECK = "${UNPACKDIR}/verify-power-config.sh"
BELUGA_POWER_SOURCE_CHECK = "${UNPACKDIR}/verify-power-source.sh"
BELUGA_TOUCH_POWER_PATCH = "${UNPACKDIR}/0024-cyttsp5-serialize-easy-wake-policy.patch"
BELUGA_FUEL_GAUGE_CYCLE_PATCH = "${UNPACKDIR}/0025-fuel-gauge-handle-scalar-cycle-count.patch"
BELUGA_FUEL_GAUGE_IMA_PATCH = "${UNPACKDIR}/0026-fuel-gauge-skip-unused-ima-ready-irq.patch"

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
            "${B}/.config" "${BELUGA_POWER_CONFIG}"; then
        bbfatal "Failed to merge ${BELUGA_POWER_CONFIG}"
    fi

    if ! oe_runmake -C "${S}" O="${B}" olddefconfig; then
        bbfatal "Failed to resolve the merged Beluga kernel configuration"
    fi
}

do_validate_beluga_power_config() {
    bbnote "Validating conservative Beluga power and safety config symbols"
    if ! sh "${BELUGA_POWER_CONFIG_CHECK}" "${B}/.config"; then
        bbfatal "Merged Beluga kernel configuration failed power policy validation"
    fi
    if ! sh "${BELUGA_POWER_SOURCE_CHECK}" "${S}" \
            "${BELUGA_TOUCH_POWER_PATCH}" \
            "${BELUGA_FUEL_GAUGE_CYCLE_PATCH}" \
            "${BELUGA_FUEL_GAUGE_IMA_PATCH}"; then
        bbfatal "Beluga kernel source is missing power candidate guards"
    fi
}

addtask validate_beluga_power_config after do_configure before do_compile
