#!/bin/sh
# Green menu: the settings page on or off (counts after a restart of the unit).
D=`dirname "$0"`
D=`cd "$D" && pwd`
if [ -d /mnt/app/eso/hmi/lsd/mibsettings ]; then sh "$D/settings_page.sh" off; else sh "$D/settings_page.sh" on; fi
exit 0
