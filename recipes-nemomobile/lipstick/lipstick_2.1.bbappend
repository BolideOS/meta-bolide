FILESEXTRAPATHS:prepend := "${THISDIR}/lipstick:"
SRC_URI:append = " file://0007-homeapplication-signal-selfpipe.patch"
SRC_URI:append = " file://0008-bolide-compositor-power-control.patch"
SRC_URI:append = " file://0009-compositor-initialise-the-ambient-mode-flag.patch"

do_install:append() {
    rm -f \
        ${D}/home/ceres/.local/share/system/privileged/Notifications/notifications.db \
        ${D}/home/ceres/.local/share/system/privileged/Notifications/notifications.db-shm \
        ${D}/home/ceres/.local/share/system/privileged/Notifications/notifications.db-wal
}

pkg_preinst:${PN}() {
    root_prefix="${D%/}"
    old_list="$D/var/lib/opkg/info/lipstick.list"

    require_ownership_proof=0
    case "$1" in
        install)
            if [ -e "$old_list" ] || [ -L "$old_list" ]; then
                require_ownership_proof=1
            fi
            ;;
        *)
            require_ownership_proof=1
            ;;
    esac

    notification_file_ownership() {
        awk -v expected="$1" -v root="$root_prefix" \
            -v canary="/usr/lib/liblipstick-qt5.so.1.0.0" '
            BEGIN { FS = "\t" }
            function non_symlink_mode(mode) {
                return mode ~ /^(01[0-7][0-7][0-7][0-7]|02[0-7][0-7][0-7][0-7]|04[0-7][0-7][0-7][0-7]|06[0-7][0-7][0-7][0-7]|010[0-7][0-7][0-7][0-7]|014[0-7][0-7][0-7][0-7])$/
            }
            NF == 0 { malformed = 1; next }
            NF == 1 {
                mode = ""
                link = ""
            }
            NF == 2 {
                mode = $2
                if (!non_symlink_mode(mode))
                    malformed = 1
                link = ""
            }
            NF == 3 {
                mode = $2
                link = $3
                if (mode !~ /^012[0-7][0-7][0-7][0-7]$/ || link == "")
                    malformed = 1
            }
            NF > 3 { malformed = 1; next }
            {
                entry = $1
                if (root != "" &&
                    index(entry, root "/") == 1) {
                    entry = substr(entry, length(root) + 1)
                }
                if (substr(entry, 1, 2) == "./")
                    entry = substr(entry, 2)
                else if (substr(entry, 1, 1) != "/")
                    entry = "/" entry
                if (entry == "/" ||
                    entry ~ /\/$/ ||
                    entry ~ /\/\// ||
                    entry ~ /\/[.][.]?(\/|$)/) {
                    malformed = 1
                    next
                }
                if (seen[entry]++)
                    malformed = 1
                if (entry == expected)
                    found = 1
                if (entry == canary)
                    recognized = 1
            }
            END {
                if (malformed)
                    print("unknown")
                else if (found)
                    print("owned")
                else if (recognized)
                    print("not-owned")
                else
                    print("unknown")
            }
        ' "$old_list"
    }

    blocked=""
    if [ "$require_ownership_proof" -eq 1 ]; then
        for path in \
            /home/ceres/.local/share/system/privileged/Notifications/notifications.db \
            /home/ceres/.local/share/system/privileged/Notifications/notifications.db-shm \
            /home/ceres/.local/share/system/privileged/Notifications/notifications.db-wal
        do
            if [ -e "$D$path" ] || [ -L "$D$path" ]; then
                ownership=""
                if [ ! -f "$old_list" ] || [ -L "$old_list" ] ||
                   [ ! -r "$old_list" ] ||
                   ! ownership=$(notification_file_ownership "$path"); then
                    blocked="$blocked $path"
                    continue
                fi
                if [ "$ownership" != "not-owned" ]; then
                    blocked="$blocked $path"
                fi
            fi
        done
    fi

    if [ -n "$blocked" ]; then
        echo "ERROR: refusing Lipstick package transition while the installed package owns, or cannot prove it does not own, live notification SQLite data:$blocked" >&2
        echo "ERROR: opkg would unlink old-owned files because the new payload no longer owns them. Preserve/migrate ownership with an explicitly verified path first." >&2
        exit 1
    fi
}
