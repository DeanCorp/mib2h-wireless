#!/bin/sh
# Wireless: the hotspot's channel (0 = automatic, 1 to 11) or its width (20 or 40
# MHz, without a number: the other one). For Android Auto and CarPlay alike.
#   hotspot_radio.sh channel N | width [20|40]
# The channel goes into the unit's own setting. The choice is also kept in
# /mnt/app/eso/aabt/hotspot_channel and hotspot_width, and used at every start of the
# unit. The channel the unit had before is kept: uninstall puts it back.
H=`dirname "$0"`
. "$H/lib_app_mount.sh"
trap app_mount_finish EXIT
A=/mnt/app/eso/aabt
if [ ! -f $A/unit.conf ] || [ ! -f $A/wlaa_hotspot ]; then echo "Not installed: use Install first."; exit 1; fi
V=$2
case "$1" in
    channel) case "$V" in 0|1|2|3|4|5|6|7|8|9|10|11) ;; *) echo "Channel: 0 (automatic) to 11."; exit 1 ;; esac ;;
    width)
        if [ -z "$V" ]; then if [ -f $A/hotspot_width ]; then V=40; else V=20; fi; fi
        case "$V" in 20|40) ;; *) echo "Width: 20 or 40."; exit 1 ;; esac ;;
    *) echo "channel or width?"; exit 1 ;;
esac
if ! mount -uw "$APP_MOUNT" 2>/dev/null; then echo "Could not change it."; exit 1; fi
APP_WRITABLE=1
if ! can_write $A; then echo "Could not change it."; exit 1; fi
keep()    # <file> <value>
{
    echo "$2" > $A/$1.new
    if [ "`cat $A/$1.new 2>/dev/null`" != "$2" ] || ! mv $A/$1.new $A/$1; then rm -f $A/$1.new; return 1; fi
    return 0
}
RC=0
if [ "$1" = channel ]; then
    if [ ! -f $A/channel_before ]; then
        WAS=`$A/wlaa_hotspot channel < /dev/null 2>/dev/null`
        if [ -z "$WAS" ]; then echo "The unit does not say its channel. Nothing changed."; exit 1; fi
        if ! keep channel_before "$WAS"; then echo "Could not keep the old channel. Nothing changed."; exit 1; fi
    fi
    sync
    if ! $A/wlaa_hotspot channel $V < /dev/null 2>/dev/null; then echo "The unit did not take the channel."; exit 1; fi
    if ! keep hotspot_channel $V; then echo "Set now, but the choice could not be kept."; RC=1; fi
    if [ "$V" = 0 ]; then SAY="Channel: automatic."; else SAY="Channel: $V."; fi
else
    if [ "$V" = 20 ]; then
        if ! keep hotspot_width 20; then echo "Could not change it."; exit 1; fi
    else
        rm -f $A/hotspot_width
    fi
    SAY="Width: $V MHz."
fi
sync
rm -f /mnt/ota/aabt/boots 2>/dev/null
if [ "`$A/wlaa_hotspot state < /dev/null 2>/dev/null`" = on ]; then
    if [ "$1:$V" = width:40 ]; then $A/wlaa_hotspot radio 40 < /dev/null 2>/dev/null; else $A/wlaa_hotspot radio < /dev/null 2>/dev/null; fi
    if [ $? -ne 0 ]; then SAY="$SAY Kept, but the hotspot did not take it now: restart the unit."; RC=1; fi
    if [ ! -f /tmp/wlaa.hotspot_watch ]; then      # it sets the choice again when the unit starts its hotspot anew
        : > /tmp/wlaa.hotspot_watch
        $A/wlaa_hotspot watch < /dev/null > /dev/null 2>&1 &
    fi
    NOW=`$A/wlaa_hotspot running < /dev/null 2>/dev/null | sed 's/ /, /'`
    if [ -n "$NOW" ]; then SAY="$SAY Running: channel $NOW MHz."; fi
else
    SAY="$SAY Used when the hotspot is on."
fi
if [ -f $A/page.sh ]; then sh $A/page.sh; fi
echo "$SAY"
exit $RC
