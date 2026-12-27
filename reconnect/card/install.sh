#!/bin/sh
# Reconnect: install, for MHI2_ER_VWG13_P4521 (MU1367) only.
#   by the card's software update, green menu > Reconnect > 2, or sh <card>/reconn/install.sh
# Adds one Java file and its line in lsd.sh (lsd_jar.sh: new file, checked, then moved into place).
# With a file LOG_ONLY.txt in reconn/ the unit behaves as from the factory and only writes the log.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
. "$D/lib_app_mount.sh"
E=/mnt/app/eso/hmi/engdefs/reconn.esd
N=Reconnect.jar
O=/mnt/ota/mib2h_reconnect
L=/mnt/app/eso/hmi/lsd
LSD_SIZE=55840541
say() { echo "$*"; echo "$*" >> "$D/install.log"; }
trap app_mount_finish EXIT
say "=== Reconnect install"
TRAIN=
for f in /net/rcc/dev/shmem/version.txt /dev/shmem/version.txt; do
    if [ -f "$f" ]; then
        TRAIN=`grep "Current train" "$f" | sed 's/Current train = //' | sed -e 's|["'"'"']||g' | sed 's/\r//'`
        break
    fi
done
case "$TRAIN" in
    MHI2_ER_VWG13_P4521|MHI2_ER_VWG13_P4521_*) ;;
    *) say "Not made for ${TRAIN:-this unit}. Nothing changed."; exit 1 ;;
esac
for f in $N lsd_jar.sh lib_app_mount.sh log.sh uninstall.sh GEM/reconn.esd; do
    if [ ! -f "$D/$f" ]; then say "Missing $D/$f. Nothing changed."; exit 1; fi
done
SZ=`ls -l /ifs/lsd.jxe 2>/dev/null | awk '{ print $5 }'`
if [ "$SZ" != "$LSD_SIZE" ]; then say "The menu software is ${SZ:-?} bytes, not the $LSD_SIZE of this train. Nothing changed."; exit 1; fi
for p in /mnt/app /mnt/ota; do
    FREE=`free_kb $p`
    if [ -z "$FREE" ] || [ "$FREE" -lt 1024 ]; then say "Only ${FREE:-?} KB free on $p (1024 needed). Nothing changed."; exit 1; fi
done
FIRST=1
if sh "$D/lsd_jar.sh" loaded $N > /dev/null 2>&1; then FIRST=0; fi
if ! mkdir -p $O 2>/dev/null || ! can_write $O; then say "No place for the log. Nothing changed."; exit 1; fi
if ! sh "$D/lsd_jar.sh" add $N "$D/$N" > "$D/lsd_jar.log" 2>&1 || ! sh "$D/lsd_jar.sh" loaded $N; then
    say "NOT INSTALLED: `sed -n '$p' "$D/lsd_jar.log"`"
    # nothing of a failed first install stays behind; lsd.sh itself was not changed
    if [ $FIRST -eq 1 ] && ! sh "$D/lsd_jar.sh" loaded $N > /dev/null 2>&1 && mount -uw /mnt/app 2>/dev/null; then
        APP_WRITABLE=1
        rm -f $L/jars/$N $L/lsd.sh.before_Reconnect $L/lsd.sh.jar_new
        rm -rf $O
    fi
    exit 1
fi
rm -f $O/LOG_ONLY
MODE="patch and log"
for f in "$D"/LOG_ONLY*; do if [ -f "$f" ]; then : > $O/LOG_ONLY; MODE="log only, the unit behaves as from the factory"; fi; done
if mount -uw /mnt/app 2>/dev/null; then
    APP_WRITABLE=1
    sed "s|\"/fs/sda0/reconn/|\"$D/|" "$D/GEM/reconn.esd" > $E.new && mv $E.new $E || say "The green menu screen was not written."
fi
sync
say "RECONNECT_OK: $MODE. It works after the unit has restarted."
