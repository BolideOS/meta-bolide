inherit systemd

systemd_prerm:prepend() {
    set -e
}

# systemd.bbclass uses a false no-user-services test as the final command.
# Keep stop/disable failures fatal under set -e, but make an otherwise
# successful prerm return success after that no-op test.
systemd_prerm:append() {
    :
}
