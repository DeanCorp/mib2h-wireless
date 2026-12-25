#!/bin/sh
# Wireless: a new made-up name and password for the car's hotspot, used from the
# next restart. The old ones are kept on the unit first (hotspot_old.sh puts them
# back). Never prints them: read them on the settings page or in the Wi-Fi menu.
H=`dirname "$0"`
. "$H/lib_app_mount.sh"
trap app_mount_finish EXIT
A=/mnt/app/eso/aabt
WHAT=${1:-new}
if [ ! -f $A/unit.conf ] || [ ! -f $A/wlaa_hotspot ]; then echo "Not installed: use Install first."; exit 1; fi
if [ -f /tmp/wlaa.hotspot_new ]; then echo "Changed already: restart the unit first."; exit 1; fi
if [ "$WHAT" = new ]; then
    if ! mount -uw "$APP_MOUNT" 2>/dev/null; then echo "Could not keep the old ones. Nothing changed."; exit 1; fi
    APP_WRITABLE=1
    if ! can_write $A; then echo "Could not keep the old ones. Nothing changed."; exit 1; fi
fi
$A/wlaa_hotspot $WHAT $A/hotspot_before < /dev/null 2>/dev/null
RC=$?
sync
if [ $RC -eq 0 ]; then
    : > /tmp/wlaa.hotspot_new
    if [ -f $A/page.sh ]; then sh $A/page.sh; fi
fi
exit $RC
