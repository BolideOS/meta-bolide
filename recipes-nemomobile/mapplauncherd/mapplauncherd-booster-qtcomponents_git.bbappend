# BolideOS: the shell is bolide-shell.service. The upstream unit requires
# asteroid-launcher.service, which does not exist here, so the preloaded
# Qt Components booster never started and every app was launched through the
# unpreloaded qt5 booster (Qt, QtQuick and the platform plugin loaded from
# scratch on each launch). This unit follows bolide-shell instead, so apps
# launched with --type=qtcomponents-qt5 fork from a booster that already has
# them loaded. See bolide-qtcomponents-launcher.bbclass for the app side.
#
# The oom_score_adj of the upstream unit is dropped: apps forked from the
# booster inherit it, and they must keep the same OOM priority as before.
FILESEXTRAPATHS:prepend := "${THISDIR}/mapplauncherd-booster-qtcomponents:"
