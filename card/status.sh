#!/bin/sh
# Wireless Android Auto test: what is installed and what happened this boot.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
B=/mnt/app/eso/bin/apps/btstack
echo "btstack: `wc -c < $B 2>/dev/null | sed 's/ //g'` bytes (wrapper is small, factory 1846503)"
if [ -f $B.aabt-factory ]; then echo "test installed"; else echo "test not installed"; fi
if [ -f /mnt/app/eso/aabt/off ]; then echo "switched OFF"; fi
if [ -f /tmp/aabt.started ]; then echo "this boot: btstack was started with the test library"; fi
if [ -f /tmp/aabt.status ]; then echo "service: `cat /tmp/aabt.status`"; else echo "service: not registered (yet)"; fi
if [ -f /tmp/aabt.log ]; then
    cp /tmp/aabt.log "$D/aabt_tmp.log" 2>/dev/null
    echo "--- last lines (whole log copied to the card):"; tail -12 /tmp/aabt.log
fi
