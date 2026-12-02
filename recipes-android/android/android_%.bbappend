do_install:append:beluga() {
    # The Beluga root init.rc owns the real QTI Bluetooth and Cxd5603 GNSS
    # service definitions. Remove generic hal-droid copies that would otherwise
    # join class "hal" and start independently of the Bolide lifecycle bundle.
    rm -f \
        ${D}/usr/libexec/hal-droid/system/etc/init/android.hardware.bluetooth@1.0-service.rc \
        ${D}/usr/libexec/hal-droid/system/etc/init/android.hardware.gnss@1.0-service.rc
}
