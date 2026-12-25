#!/bin/sh
# Wireless test: START by itself after a restart. Run by btstack_wrapper.sh, once
# per boot, only when "Start by itself" was switched on in the menu.
# Guard: the count in /mnt/ota/aabt/boots goes up before each start and back to 0
# when the unit has run for 90 s afterwards. After three starts in a row that
# did not last, nothing starts any more until it is switched on again.
exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-      # nothing of the launcher's stays open
PATH=$PATH:/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/usr/bin
export PATH
unset LD_PRELOAD AABT_ON
A=/mnt/app/eso/aabt
G=/mnt/ota/aabt
L=/tmp/wlaa.boot
if [ -f $L ] || [ -f $A/off ] || [ ! -f $A/autostart ] || [ ! -f $A/unit.conf ]; then exit 0; fi
echo "waiting for the unit" > $L
. $A/unit.conf
if [ -r /dev/ooc/startup ]; then
    MODE=`cat /dev/ooc/startup 2>/dev/null`
    if [ "$MODE" != normal ]; then echo "not started: the unit is in mode $MODE" > $L; exit 0; fi
fi
n=0
while [ ! -e $USB_NODE ] || [ ! -f /tmp/uaputl.cfg ]; do
    sleep 2; n=$((n+1))
    if [ $n -ge 60 ]; then break; fi
done
sleep ${AABT_SETTLE:-15}
N=`cat $G/boots 2>/dev/null`
case "$N" in 0|1|2|3) ;; *) N=0 ;; esac
if [ $N -ge 3 ]; then
    echo "NOT STARTED: three starts in a row did not last. Switch 'Start by itself' off and on to try again" > $L
    exit 0
fi
mkdir -p $G 2>/dev/null
N=$((N+1))
echo $N > $G/boots 2>/dev/null
sync
if [ "`cat $G/boots 2>/dev/null`" != $N ]; then echo "not started: cannot keep count in $G" > $L; exit 0; fi
echo "started by itself:" > $L
sh $A/wlaa_start.sh >> $L 2>&1
sleep ${AABT_PROVEN:-90}
echo 0 > $G/boots
exit 0
