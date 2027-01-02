#!/bin/sh
# The watch's half of record.sh.
dir=/tmp/framerec
# In /run: a reboot removes it by itself.
drop=/run/user/1000/systemd/user/bolide-shell.service.d
user() { su - ceres -c "export XDG_RUNTIME_DIR=/run/user/1000; $*" </dev/null; }
restart() { user "systemctl --user daemon-reload; systemctl --user restart bolide-shell"; }

# For scenes: film starts the recording, cut ends it.
film() { : > $dir/on; sleep 0.3; }
cut() { rm -f $dir/on; }

case $1 in
install)
    user "mkdir -p $drop"
    printf '[Service]\nEnvironment=LD_PRELOAD=%s\n' $dir/framerec.so \
        > $drop/framerec.conf
    restart
    ;;
remove)
    rm -f $drop/framerec.conf
    rmdir $drop
    restart
    rm -f $dir/*
    rmdir $dir
    ;;
clip)
    rm -f $dir/done $dir/clip.raw
    . $dir/scene.sh
    cut
    n=0
    while [ ! -e $dir/done ] && [ $n -lt 100 ]; do
        sleep 0.1
        n=$((n + 1))
    done
    cat $dir/done
    ;;
esac
