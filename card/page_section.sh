#!/bin/sh
# Our section "Wireless" on the settings page, when a page is on this unit (ours or another card's).
D=`dirname "$0"`
D=`cd "$D" && pwd`
PAGE=/mnt/app/eso/hmi/lsd/mibsettings/apps
if [ ! -d $PAGE ]; then echo "No settings page on this unit: use the green menu > Wireless."; exit 0; fi
if ! mount -uw /mnt/app 2>/dev/null; then echo "Settings page: section not added."; exit 1; fi
RC=0
for f in mib2h-wireless.idx mib2h-wireless.msd; do
    if ! cp "$D/$f" $PAGE/$f.new 2>/dev/null || ! mv $PAGE/$f.new $PAGE/$f; then rm -f $PAGE/$f.new; RC=1; fi
done
if [ $RC -eq 0 ]; then echo "Settings page: section Wireless added."
else rm -f $PAGE/mib2h-wireless.*; echo "Settings page: section not added."; fi
sync
mount -ur /mnt/app 2>/dev/null
exit $RC
