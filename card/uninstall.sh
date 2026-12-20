#!/bin/sh
# Wireless Android Auto test: uninstall. Puts the factory btstack back and
# removes the test files and the green-menu screen.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
. "$D/lib_app_mount.sh"
B=/mnt/app/eso/bin/apps/btstack
FAC=$B.aabt-factory
LOG="$D/install.log"
say() { echo "$*"; echo "$*" >> "$LOG"; }
finish() { app_mount_finish; }
trap finish EXIT
say "=== aabt uninstall"
SZ=`wc -c < "$B" 2>/dev/null | sed 's/ //g'`
SRC=
if [ "$SZ" = 1846503 ]; then say "btstack is already the factory program."
elif [ -f "$FAC" ]; then SRC=$FAC
elif [ -f "$D/backup/btstack" ]; then SRC="$D/backup/btstack"
else say "No factory btstack found, on the unit or on this card. Nothing changed."; exit 1; fi
if ! mount -uw "$APP_MOUNT" 2>/dev/null; then say "Cannot remount $APP_MOUNT read-write. Nothing changed."; exit 1; fi
APP_WRITABLE=1
if [ -n "$SRC" ]; then
    S2=`wc -c < "$SRC" 2>/dev/null | sed 's/ //g'`
    if [ "$S2" != 1846503 ]; then say "$SRC is $S2 bytes, not the factory program. btstack left as it is."; exit 1; fi
    cp -p "$SRC" "$B.aabt-new" 2>/dev/null
    S3=`wc -c < "$B.aabt-new" 2>/dev/null | sed 's/ //g'`
    if [ "$S3" != 1846503 ]; then rm -f "$B.aabt-new"; say "Copy failed. btstack left as it is."; exit 1; fi
    chmod 755 "$B.aabt-new"
    mv "$B.aabt-new" "$B" || { say "Rename failed. btstack left as it is."; exit 1; }
    say "Factory btstack back in place."
fi
sync
rm -f "$FAC"
rm -rf /mnt/app/eso/aabt
rm -f /mnt/app/eso/hmi/engdefs/aabt.esd
sync
say "Test removed. Restart the unit. The backup stays on the card: $D/backup/btstack"
exit 0
