#!/bin/sh
# Reconnect: remove everything. The log is copied to the card first.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null
. "$D/lib_app_mount.sh"
N=Reconnect.jar
L=/mnt/app/eso/hmi/lsd
trap app_mount_finish EXIT
sh "$D/log.sh"
if sh "$D/lsd_jar.sh" loaded $N > /dev/null 2>&1; then
    if ! sh "$D/lsd_jar.sh" remove $N > "$D/lsd_jar.log" 2>&1 || sh "$D/lsd_jar.sh" loaded $N; then
        echo "COULD NOT BE REMOVED: `sed -n '$p' "$D/lsd_jar.log"`"; exit 1
    fi
fi
if ! mount -uw /mnt/app 2>/dev/null; then echo "Could not remove the files."; exit 1; fi
APP_WRITABLE=1
rm -f $L/jars/$N $L/lsd.sh.before_Reconnect /mnt/app/eso/hmi/engdefs/reconn.esd
rm -rf /mnt/ota/mib2h_reconnect
sync
echo "Removed. The factory behaviour is back after the unit has restarted."
