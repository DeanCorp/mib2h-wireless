#!/bin/sh
# Run by final/finalScript.sh after the update:
#   menu_ready.sh <card path> <HW> <medium>
# Installs the test (install.sh), or, with a file named UNINSTALL in aabt/, removes it. Result: aabt/update_result.txt.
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
        # The same install as in the menu, with all its checks. It also writes the menu
        # screen, so it does not matter whether the update copied that.
        if sh "$D/install.sh" && grep "\"$D/install.sh\"" "$E" >/dev/null 2>&1; then
            echo "AABT_OK"
            echo "Installed. After the restart: settings page > Wireless, or green menu > Wireless."
        else
            echo "NOT INSTALLED. See above."
        fi
    fi
} > "$D/update_result.txt" 2>&1
exit 0
