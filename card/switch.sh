#!/bin/sh
# Wireless test: turns one switch over. Called by aa_switch.sh, cp_switch.sh and
# boot_switch.sh. The switches are files in /mnt/app/eso/aabt.
. "`dirname "$0"`/lib_app_mount.sh"
trap app_mount_finish EXIT
A=/mnt/app/eso/aabt
case "$1" in
    aa)   F=aa_off;    NAME="Android Auto";    THERE=OFF; GONE=ON ;;
    cp)   F=cp_on;     NAME="CarPlay (step 1)"; THERE=ON; GONE=OFF ;;
    boot) F=autostart; NAME="Start by itself"; THERE=ON;  GONE=OFF ;;
    *) echo "aa, cp or boot?"; exit 1 ;;
esac
if [ ! -f $A/unit.conf ]; then echo "Not installed: use Install first."; exit 1; fi
if ! mount -uw "$APP_MOUNT" 2>/dev/null; then echo "Could not change it."; exit 1; fi
APP_WRITABLE=1
if [ -f $A/$F ]; then
    rm -f $A/$F
    if [ -f $A/$F ]; then echo "Could not change it."; exit 1; fi
    NOW=$GONE
else
    if ! : > $A/$F; then echo "Could not change it."; exit 1; fi
    NOW=$THERE
fi
sync
if [ "$1" = boot ]; then
    rm -f /mnt/ota/aabt/boots 2>/dev/null
    echo "$NAME: $NOW, from the next restart."
else
    echo "$NAME: $NOW. Restart the unit, then START."
fi
exit 0
