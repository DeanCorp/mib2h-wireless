#!/bin/sh
# Run by final/finalScript.sh after the update copied the menu screen:
#   menu_ready.sh <card path> <HW> <medium>
# Installs nothing. Points the screen at this card when it isn't in slot 1, or, with a
# file named UNINSTALL in aabt/, removes the test. Result: aabt/update_result.txt.
PATH=/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:$PATH
export PATH
CARD=$1
D=$CARD/aabt
E=/mnt/app/eso/hmi/engdefs/aabt.esd
# Switched off, so the update doesn't start again at the restart.
if [ -f "$CARD/Swdlautorun.txt" ]; then mv "$CARD/Swdlautorun.txt" "$CARD/_Swdlautorun.txt"; fi
UN=
for f in "$D"/*; do
    case "${f##*/}" in
        *.sh) ;;
        [Uu][Nn][Ii][Nn][Ss][Tt][Aa][Ll][Ll]|[Uu][Nn][Ii][Nn][Ss][Tt][Aa][Ll][Ll].*) UN=1 ;;
    esac
done
{
    echo "AA Bluetooth test, card update (card=$CARD)"
    if [ -n "$UN" ]; then
        sh "$D/uninstall.sh"
    else
        . "$D/lib_app_mount.sh"
        if [ "$CARD" != /fs/sda0 ] && [ -f "$E" ] && mount -uw "$APP_MOUNT" 2>/dev/null; then
            APP_WRITABLE=1
            if sed "s|\"/[^\"]*/aabt/|\"$D/|" "$E" > "$E.new" && grep "\"$D/install.sh\"" "$E.new" >/dev/null; then
                mv "$E.new" "$E"
            else
                rm -f "$E.new"
            fi
            sync
            app_mount_finish
        fi
        if grep "\"$D/install.sh\"" "$E" >/dev/null 2>&1; then
            echo "AABT_MENU_OK"
            echo "The test is NOT installed yet. Restart the unit, then green menu >"
            echo "AABluetoothTest > 2. Install test."
        else
            echo "The menu screen is missing or points at another card: $E"
        fi
    fi
} > "$D/update_result.txt" 2>&1
exit 0
