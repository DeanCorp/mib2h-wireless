#!/bin/sh
# Reconnect: copy the log to the card and show its last lines. No names, addresses or numbers of phones are in it.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null
O=/mnt/ota/mib2h_reconnect
if [ ! -f $O/log.txt ]; then echo "No log yet. It starts after the unit has restarted and a phone was plugged in."; exit 0; fi
if [ -f $O/PATCH_ON ]; then echo "Mode: patch and log"; else echo "Mode: log only"; fi
# under another name first, so a full card never leaves a cut log that looks complete
OUT=$D/reconnect_log
OLD=
if [ -f $O/log_old.txt ]; then OLD=$O/log_old.txt; fi
if cat $OLD $O/log.txt > "$OUT.new" 2>/dev/null && mv "$OUT.new" "$OUT.txt"; then sync; echo "Saved: reconn/reconnect_log.txt on the card"
else rm -f "$OUT.new"; echo "THE LOG WAS NOT SAVED: the card is full or read-only."; fi
tail -8 $O/log.txt
