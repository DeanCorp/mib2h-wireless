#!/bin/sh
# Wireless: the car's hotspot on or off (without a word: the other way round).
# The same switch as in the unit's Wi-Fi menu.
A=/mnt/app/eso/aabt
if [ ! -f $A/wlaa_hotspot ]; then echo "Not installed: use Install first."; exit 1; fi
TO=$1
if [ -z "$TO" ]; then
    case "`$A/wlaa_hotspot state < /dev/null 2>/dev/null`" in
        on) TO=off ;;
        off) TO=on ;;
        *) echo "Hotspot: the unit does not say. Use its Wi-Fi menu."; exit 1 ;;
    esac
fi
case "$TO" in on|off) ;; *) echo "on or off?"; exit 1 ;; esac
$A/wlaa_hotspot $TO < /dev/null 2>/dev/null
RC=$?
if [ -f $A/page.sh ]; then sh $A/page.sh; fi
exit $RC
