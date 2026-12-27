#!/bin/sh
# Card test in the unit simulator image: docker run ... -v <card>:/card:ro -v <lsd.sh>:/lsd.sh:ro -v .../reconnect:/r:ro mib-unit-sim:3 sh /r/card_test.sh
# It replaces system files: only ever inside the container.
if [ ! -f /.dockerenv ] || [ ! -d /simtools ] || [ ! -d /card/reconn ]; then echo "only in the simulator container"; exit 2; fi
T=/simtools; PASS=0; FAIL=0
ok() { if [ "$1" = 0 ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL: $2"; fi; }
snap() { find /mnt/app /mnt/ota -type f | $T/sort | while read f; do $T/md5sum "$f"; done; }
L=/mnt/app/eso/hmi/lsd; E=/mnt/app/eso/hmi/engdefs; O=/mnt/ota/mib2h_reconnect
for p in mount sync; do rm -f /bin/$p; { echo '#!/bin/sh'; echo 'exit 0'; } > /bin/$p; chmod 755 /bin/$p; done
rm -f /bin/df; { echo '#!/bin/sh'; echo 'echo "/dev/mnand0t177 1404880 912191 `cat /tmp/free 2>/dev/null || echo 492689` 65% /mnt/app/"'; echo 'echo "/dev/mnand0t179 4730784 153056 `cat /tmp/free_ota 2>/dev/null || echo 4577728` 4% /mnt/ota/"'; } > /bin/df; chmod 755 /bin/df
size() { mkdir -p /ifs; rm -f /ifs/lsd.jxe; head -c 1 /dev/zero | dd of=/ifs/lsd.jxe bs=1 seek=$(($1 - 1)) 2>/dev/null; }
unit()
{
    rm -rf /mnt/app/eso /mnt/ota /fs /tmp/free /tmp/free_ota
    CARD=${1:-/fs/sda0}; D=$CARD/reconn; mkdir -p $L/jars $E /mnt/ota /net/rcc/dev/shmem $CARD
    cp -R /card/. $CARD/; cp /lsd.sh $L/lsd.sh; size 55840541
    echo "Current train = '${TRAIN_NOW:-MHI2_ER_VWG13_P4521_2}'" > /net/rcc/dev/shmem/version.txt
    snap > /tmp/s0
    cp $D/GEM/reconn.esd $E/         # what the update itself copies
}
ready() { sh $D/final/menu_ready.sh $CARD HW medium; }
same() { snap > /tmp/now; $T/cmp -s /tmp/s0 /tmp/now; ok $? "$1"; }
loaded() { sh $D/lsd_jar.sh loaded Reconnect.jar > /dev/null 2>&1; }

# parts, each in a container of its own: a card slot, or "refuse"
if [ "$1" != refuse ]; then
    C=$1
    unit $C; ready
    grep RECONNECT_OK $D/update_result.txt > /dev/null; ok $? "$C: installed: `cat $D/update_result.txt`"
    loaded; ok $? "$C: loaded"
    $T/cmp -s $D/Reconnect.jar $L/jars/Reconnect.jar; ok $? "$C: the jar is complete"
    [ "`grep -c Reconnect.jar $L/lsd.sh`" = 1 ]; ok $? "$C: one line"
    [ "`grep -v Reconnect.jar $L/lsd.sh | $T/md5sum`" = "`$T/md5sum < /lsd.sh`" ]; ok $? "$C: the rest of lsd.sh is unchanged"
    grep "\"$D/log.sh\"" $E/reconn.esd > /dev/null; ok $? "$C: the menu names this card"
    [ ! -f $O/LOG_ONLY ]; ok $? "$C: patch on"
    [ ! -f $CARD/Swdlautorun.txt ]; ok $? "$C: no update loop"
    sh $D/install.sh > /dev/null; [ "`grep -c Reconnect.jar $L/lsd.sh`" = 1 ]; ok $? "$C: installed twice, still one line"
    sh $D/log.sh | grep "No log yet" > /dev/null; ok $? "$C: no log yet"
    echo "1 +0s MENU STARTED, patch on" > $O/log.txt; sh $D/log.sh > /tmp/out; grep "MENU STARTED" $D/reconnect_log.txt > /dev/null; ok $? "$C: log saved"
    echo "old" > $O/log_old.txt; sh $D/log.sh > /dev/null; [ "`$T/head -1 $D/reconnect_log.txt 2>/dev/null || sed -n 1p $D/reconnect_log.txt`" = old ]; ok $? "$C: old log first"
    sh $D/uninstall.sh > /tmp/out; same "$C: uninstall leaves nothing: `cat /tmp/out`"
else
unit; cp $D/options*/LOG_ONLY.txt $D/; ready; [ -f $O/LOG_ONLY ] && loaded; ok $? "log only"
rm $D/LOG_ONLY.txt; sh $D/install.sh > /dev/null; [ ! -f $O/LOG_ONLY ]; ok $? "log only taken off again"
cp $D/options*/UNINSTALL.txt $D/; ready; same "uninstall by the update"
# refused: nothing may change
TRAIN_NOW=MHI2_ER_VWG13_K4525_1; unit; ready; same "another train"; TRAIN_NOW=MHI2_ER_VWG13_P45210; unit; ready; same "a longer train name"; TRAIN_NOW=
unit; size 55840540; ready; same "another menu software"
unit; echo 900 > /tmp/free; ready; same "no space on /mnt/app"
unit; echo 900 > /tmp/free_ota; ready; same "no space on /mnt/ota"
unit; rm $D/Reconnect.jar; ready; same "jar missing"
unit; sed 's/^\$J9 /#J9 /' /lsd.sh > $L/lsd.sh; rm $E/reconn.esd; snap > /tmp/s0; cp $D/GEM/reconn.esd $E/; ready; same "an unknown lsd.sh is left alone: `$T/diff /tmp/s0 /tmp/now 2>/dev/null`"
fi
echo "$PASS passed, $FAIL failed"; [ $FAIL = 0 ]
