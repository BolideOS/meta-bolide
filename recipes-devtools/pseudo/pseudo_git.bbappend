# Match the upstream whinlatter fix for tar's openat2 usage on updated hosts.
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRCREV = "56e1f8df4761da60e41812fc32b1de797d1765e9"
PV = "1.9.3+git"
SRC_URI:remove = "file://0001-configure-Prune-PIE-flags.patch file://glibc238.patch"
