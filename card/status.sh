#!/bin/sh
# Wireless Android Auto test: what is installed and what happened this boot.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
B=/mnt/app/eso/bin/apps/btstack
echo "btstack: `wc -c < $B 2>/dev/null | sed 's/ //g'` bytes (the wrapper is small)"
if [ -f $B.aabt-factory ]; then echo "test installed"; else echo "test not installed"; fi
if [ -f /mnt/app/eso/aabt/off ]; then echo "switched OFF"; fi
if [ -f /tmp/aabt.started ]; then echo "this boot: btstack was started with the test library"; fi
if [ -f /tmp/wlaa.off ]; then echo "wireless: stopped"
elif [ -f /tmp/wlaa.ready ]; then echo "wireless: running"
elif [ -f /tmp/wlaa.loaded ]; then echo "wireless: started, but not listening"
else echo "wireless: not started since the restart"; fi
echo "the car's own Wi-Fi: `cat /tmp/wlaa.wifi_mode 2>/dev/null || echo normal, not started`"
if [ -f /tmp/wlaa.wifi_paused ]; then echo "  stopped right now"; fi
if [ -f /tmp/wlaa_wifi.log ]; then
    cp /tmp/wlaa_wifi.log "$D/wlaa_wifi_tmp.log" 2>/dev/null
    tail -4 /tmp/wlaa_wifi.log
fi
if [ -f /tmp/wlaa.log ]; then
    cp /tmp/wlaa.log "$D/wlaa_tmp.log" 2>/dev/null
    echo "--- USB half:"; tail -8 /tmp/wlaa.log
fi
if [ -f /tmp/aabt.status ]; then echo "service: `cat /tmp/aabt.status`"; else echo "service: not registered (yet)"; fi
if [ -f /tmp/aabt.log ]; then
    cp /tmp/aabt.log "$D/aabt_tmp.log" 2>/dev/null
    echo "--- last lines (whole log copied to the card):"; tail -12 /tmp/aabt.log
fi
