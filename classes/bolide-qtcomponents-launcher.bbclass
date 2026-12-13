# Launch the app's /usr/bin script through the preloaded qtcomponents-qt5
# booster instead of the unpreloaded qt5 booster. The upstream AsteroidOS 2.0
# launcher scripts hardcode --type=qt5; the booster unit that serves the
# qtcomponents-qt5 type is booster-qtcomponents-qt5.service (see
# mapplauncherd-booster-qtcomponents_git.bbappend).

do_install:append() {
    found=0
    for launcher in ${D}${bindir}/*; do
        [ -f "$launcher" ] || continue
        if grep -q -- '--type=qt5 ' "$launcher"; then
            sed -i 's/--type=qt5 /--type=qtcomponents-qt5 /' "$launcher"
            found=1
        fi
    done
    if [ "$found" = 0 ]; then
        bbfatal "No launcher script with --type=qt5 found in ${D}${bindir}"
    fi
}
