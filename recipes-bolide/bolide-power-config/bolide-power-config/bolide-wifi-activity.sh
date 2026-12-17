#!/bin/sh
# Is the Wi-Fi radio in use? Asked by powerd's Wi-Fi idle shutdown while the
# user's Wi-Fi request is on.
#
#   exit 0  a Wi-Fi network is connected or being joined, or the watch is
#           sharing its Wi-Fi (tethering)
#   exit 1  connman is not running, or no Wi-Fi network is connected, being
#           joined or shared
#   exit 2  cannot tell (connmanctl failed or timed out): powerd must not
#           switch the radio off on this
#
# It never starts connman: the unit state is the cheap, certain liveness
# check, and a stopped connman means nothing is using the radio.

set -u

CONNMANCTL=${BOLIDE_CONNMANCTL_BIN:-connmanctl}
SYSTEMCTL=${BOLIDE_SYSTEMCTL_BIN:-systemctl}
TIMEOUT=${BOLIDE_WIFI_ACTIVITY_TIMEOUT_SECONDS:-3}

"$SYSTEMCTL" is-active --quiet connman.service 2>/dev/null || exit 1

# A hung connmand must not hang the idle watch: bound every query.
query()
{
    if command -v timeout >/dev/null 2>&1; then
        timeout "$TIMEOUT" "$CONNMANCTL" "$@"
    else
        "$CONNMANCTL" "$@"
    fi
}

# One line per service: favourite, autoconnect and state flags (O online,
# R ready, a association, c configuration, d disconnecting, blank when idle),
# then the name and the service id, whose prefix names the technology.
services=$(query services 2>/dev/null) || exit 2
printf '%s\n' "$services" |
    awk '$NF ~ /^wifi_/ && substr($0, 3, 1) ~ /[ORacd]/ { found = 1 }
         END { exit !found }' && exit 0

technologies=$(query technologies 2>/dev/null) || exit 2
# connman always lists a Wi-Fi technology while its driver is loaded; no
# entry means it cannot be asked, not that the radio is idle.
printf '%s\n' "$technologies" | grep -q '^/net/connman/technology/wifi$' ||
    exit 2
printf '%s\n' "$technologies" |
    awk '/^\/net\/connman\/technology\// { wifi = ($0 ~ /\/wifi$/) }
         wifi && /Tethering = True/ { found = 1 }
         END { exit !found }' && exit 0
exit 1
