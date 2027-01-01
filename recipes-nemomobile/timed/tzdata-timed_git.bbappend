# timed refuses a time zone that is not in this list, and the list is older
# than these zones.
NEW_ZONES = " \
    America/Ciudad_Juarez America/Coyhaique America/Fort_Nelson \
    America/Nuuk America/Punta_Arenas Asia/Atyrau Asia/Barnaul \
    Asia/Famagusta Asia/Qostanay Asia/Tomsk Asia/Yangon \
    Europe/Astrakhan Europe/Kirov Europe/Kyiv Europe/Saratov \
    Europe/Ulyanovsk Pacific/Bougainville Pacific/Kanton \
"

do_install:append() {
    printf '%s\n' ${NEW_ZONES} >> ${D}/usr/share/tzdata-timed/zone.alias
}
