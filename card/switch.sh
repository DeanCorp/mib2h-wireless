#!/bin/sh
# Wireless test: turns one switch over, or sets it (second word 0 or 1). Called by
# aa_switch.sh, cp_switch.sh, boot_switch.sh and page_set.sh. The switches are files in /mnt/app/eso/aabt.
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
IS=1
if [ -f $A/$F ]; then NOW=$THERE; else NOW=$GONE; fi
if [ "$NOW" = OFF ]; then IS=0; fi
if [ "$2" = $IS ]; then :
elif [ -f $A/$F ]; then
    rm -f $A/$F
    if [ -f $A/$F ]; then echo "Could not change it."; exit 1; fi
    NOW=$GONE
else
    if ! : > $A/$F; then echo "Could not change it."; exit 1; fi
    NOW=$THERE
fi
sync
if [ -f $A/page.sh ]; then sh $A/page.sh; fi
if [ "$1" = boot ]; then
    rm -f /mnt/ota/aabt/boots 2>/dev/null
    echo "$NAME: $NOW, from the next restart."
else
    echo "$NAME: $NOW. Restart the unit, then START."
fi
exit 0
