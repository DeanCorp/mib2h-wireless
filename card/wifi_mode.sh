#!/bin/sh
# Wireless Android Auto test: what the car's own Wi-Fi does. Called with the
# mode by wifi_normal.sh, wifi_paused.sh and wifi_off.sh. The hotspot is never
# touched. Kept in /mnt/app/eso/aabt/wifi_mode; works at once when running.
. "`dirname "$0"`/lib_app_mount.sh"
trap app_mount_finish EXIT
M=$1
A=/mnt/app/eso/aabt
case "$M" in normal|paused|off) ;; *) echo "normal, paused or off?"; exit 1 ;; esac
if [ ! -f $A/unit.conf ]; then echo "Not installed: use Install first."; exit 1; fi
if ! mount -uw "$APP_MOUNT" 2>/dev/null; then echo "Could not change it."; exit 1; fi
APP_WRITABLE=1
if ! echo $M > $A/wifi_mode; then echo "Could not change it."; exit 1; fi
sync
if [ -f $A/page.sh ]; then sh $A/page.sh; fi
if [ -f /tmp/wlaa.wifi_helper ]; then
    echo $M > /tmp/wlaa.wifi_mode; echo "The car's own Wi-Fi: $M, from now on."
else
    echo "The car's own Wi-Fi: $M, from the next START."
fi
exit 0
