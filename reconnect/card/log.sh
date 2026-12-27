#!/bin/sh
# Reconnect: copy the log to the card and show its last lines. No names, addresses or numbers of phones are in it.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null
O=/mnt/ota/mib2h_reconnect
if [ ! -f $O/log.txt ]; then echo "No log yet. It starts after the unit has restarted and a phone was plugged in."; exit 0; fi
if [ -f $O/LOG_ONLY ]; then echo "Mode: log only"; else echo "Mode: patch and log"; fi
if cat $O/log_old.txt $O/log.txt > "$D/reconnect_log.txt" 2>/dev/null || [ -s "$D/reconnect_log.txt" ]; then sync; echo "Saved: reconn/reconnect_log.txt on the card"
else echo "Could not write to the card."; fi
tail -8 $O/log.txt
