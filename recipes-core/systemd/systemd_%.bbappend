do_install:append() {
    # The image remains in compatibility mode until the Week transaction
    # service explicitly chooses otherwise. The upstream AsteroidOS image
    # installs a permanent linger marker here; the lifecycle initializer
    # applies linger at boot only when the persistent mode permits it.
    rm -f ${D}${localstatedir}/lib/systemd/linger/ceres
}
