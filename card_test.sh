#!/bin/sh
# Card test in the unit simulator image, run by build.sh. btstack is a stand-in script padded to
# the factory size that prints how it was started, so the wrapper is really run too.
# It deletes and replaces system files: only ever inside the simulator container.
if [ ! -f /.dockerenv ] || [ ! -d /simtools ] || [ ! -d /w/dist/aabt-step2b ]; then echo "only in the simulator container"; exit 2; fi
T=/simtools; PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }
B=/mnt/app/eso/bin/apps/btstack; E=/mnt/app/eso/hmi/engdefs/aabt.esd
mkdir -p /mnt/ota; snap() { find /mnt/app /mnt/ota -type f | $T/sort | while read f; do $T/md5sum "$f"; done; }
unit()
{
    rm -rf /mnt/app/eso /mnt/ota/aabt /dev/ooc /tmp/wcp* /tmp/uaputl.cfg /tmp/hs_calls /tmp/sim_hs /tmp/sim_ch /tmp/sim_no* /fs /net/rcc/dev/shmem /tmp/aabt* /tmp/wlaa* /tmp/devu-wlaa.so /tmp/mnt_args /tmp/sim_free
    mkdir -p /mnt/app/eso/bin/apps /mnt/app/eso/hmi/engdefs /net/rcc/dev/shmem ${1:-/fs/sda0}
    CARD=${1:-/fs/sda0}; D=$CARD/aabt
    cp -R /w/dist/aabt-step2b/. $CARD/
    { echo '#!/bin/sh'; echo 'echo "factory preload=$LD_PRELOAD on=$AABT_ON args=$*"; exit 0'; } > $B
    n=$((1846503 - `wc -c < $B`)); head -c $n /dev/zero >> $B; chmod 755 $B
    echo "Current train = 'MHI2_ER_VWG13_P4521_2'" > /net/rcc/dev/shmem/version.txt
    snap > /tmp/s0
    cp $D/GEM/aabt.esd $E          # what the update itself copies
    snap > /tmp/s1
}
is() { snap > /tmp/now; $T/cmp -s $1 /tmp/now; }
ready() { sh $D/final/menu_ready.sh $CARD HW medium; }
mkdir -p /sbin; head -c 130979 /dev/zero > /sbin/io-usb
for p in mount sync; do rm -f /bin/$p; { echo '#!/bin/sh'; echo 'exit 0'; } > /bin/$p; chmod 755 /bin/$p; done
rm -f /bin/mount; cat > /bin/mount <<'X'
#!/bin/sh
if [ "$1" = -T ]; then echo "$*" >> /tmp/mnt_args; [ -f /tmp/sim_nomount ] && exit 1; echo "10.173.189.1 7501" > /tmp/wlaa.ready; fi
exit 0
X
chmod 755 /bin/mount
rm -f /bin/df; { echo '#!/bin/sh'; echo 'echo "/dev/mnand0t177 1404880 912191 `cat /tmp/sim_free 2>/dev/null || echo 492689` 65% /mnt/app/"'; } > /bin/df; chmod 755 /bin/df

# the Wi-Fi helper is an ARM program: a stand-in takes its place
helper()
{
    { echo '#!/bin/sh'; echo 'echo "$*" >> /tmp/wlaa_helper'; } > $D/wlaa_wifi
    { echo '#!/bin/sh'; echo 'echo "$*" >> /tmp/hs_calls; case "$1" in on) echo 1 > /tmp/sim_hs; echo "Hotspot: on." ;; off) echo 0 > /tmp/sim_hs; echo "Hotspot: off." ;; state) [ "`cat /tmp/sim_hs 2>/dev/null`" = 1 ] && echo on || echo off ;; new) [ -f /tmp/sim_nonew ] && exit 1; echo "the old ones" > "$2"; echo "New hotspot" ;; old) [ -f "$2" ] || exit 1 ;; channel) if [ -n "$2" ]; then [ -f /tmp/sim_nochan ] && exit 1; echo $2 > /tmp/sim_ch; else cat /tmp/sim_ch 2>/dev/null; fi ;; radio) [ -f /tmp/sim_noradio ] && exit 1 ;; running) echo "6 20" ;; esac; exit 0'; } > $D/wlaa_hotspot
    { echo '#!/bin/sh'; echo '[ -f /tmp/sim_nochip ] && { echo "NO CHIP" > /tmp/wcp.status; exit 1; }'; echo 'echo run >> /tmp/wcp_runs; echo 57342 > /tmp/wcp.ready; echo "Apple chip ok" > /tmp/wcp.status'; } > $D/wcp_bt
}
st() { sh $D/wlaa_start.sh > /tmp/out 2>&1; }
# two halves, each in a container of its own: "switches", and everything else
if [ "$1" = switches ]; then
A=/mnt/app/eso/aabt; unit; echo 11 > /tmp/sim_ch; helper; sh $D/install.sh > /dev/null 2>&1
# the shared settings page: our section, through its own setter
P=/tmp/wlaa.page; M=$A/page_set.sh; v() { sed -n "s/^$1=//p" $P; }
[ "`v ANDROID_AUTO``v CARPLAY``v START_BY_ITSELF``v CAR_WIFI`" = 100paused ] && ls -l $P | grep -q '^-rw------- ' && ok || { bad "page values after install"; cat $P; }
[ ! -d /mnt/app/eso/hmi/lsd/mibsettings ] && ok || bad "no page on the unit: no folder made"
mkdir -p /mnt/app/eso/hmi/lsd/mibsettings/apps; sh $D/install.sh > /tmp/out 2>&1; grep -q 'section Wireless added' /tmp/out && $T/cmp -s $D/mib2h-wireless.idx /mnt/app/eso/hmi/lsd/mibsettings/apps/mib2h-wireless.idx && [ -f /mnt/app/eso/hmi/lsd/mibsettings/apps/mib2h-wireless.msd ] && ok || bad "page section"
for f in `sed -n 's/^[AW] [^ ]* //p' $D/mib2h-wireless.idx`; do [ -f $f ] && ok || bad "page names $f"; done
for k in "ANDROID_AUTO 0" "ANDROID_AUTO 0" "ANDROID_AUTO 1" "CARPLAY 1" "CARPLAY 0" "START_BY_ITSELF 1" "START_BY_ITSELF 0" "HOTSPOT 1" "HOTSPOT 0" "HOTSPOT 1" "CAR_WIFI off" "CAR_WIFI normal" "CAR_WIFI paused"; do
    set -- $k; sh $M $1 $2 > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`v $1`" = $2 ] && ok || { bad "page sets $k"; cat /tmp/out; }; done
# hotspot channel and width
[ "`v HOTSPOT_CHANNEL`:`v HOTSPOT_WIDTH`" = 11:40 ] && [ ! -f $A/hotspot_channel ] && ok || bad "page shows the unit's own channel"
: > /tmp/sim_nochan; sh $M HOTSPOT_CHANNEL 3 > /dev/null 2>&1; [ $? -ne 0 ] && [ ! -f $A/hotspot_channel ] && ok || bad "channel not taken: not kept"; rm -f /tmp/sim_nochan $A/channel_before
mv /tmp/sim_ch /tmp/sim_ch1; sh $M HOTSPOT_CHANNEL 3 > /dev/null 2>&1; [ $? -ne 0 ] && [ ! -f $A/channel_before ] && ok || bad "channel unknown: nothing changed"; mv /tmp/sim_ch1 /tmp/sim_ch
for k in 0 1 2 3 4 5 6 7 8 9 10 11; do sh $M HOTSPOT_CHANNEL $k > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`v HOTSPOT_CHANNEL`" = $k ] && [ "`cat /tmp/sim_ch`" = $k ] && [ "`cat $A/hotspot_channel`" = $k ] && ok || { bad "page sets channel $k"; cat /tmp/out; }; done
[ "`cat $A/channel_before`" = 11 ] && ok || bad "the first channel is kept"
for k in 0 1 2 3 4 5 6 7 8 9 10 11; do sh $D/ch/$k.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`cat /tmp/sim_ch`" = $k ] && grep -q '^Channel: ' /tmp/out && ok || { bad "menu sets channel $k"; cat /tmp/out; }; done
sh $M HOTSPOT_WIDTH 20 > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`v HOTSPOT_WIDTH`" = 20 ] && grep -q 'Running: channel 6, 20 MHz' /tmp/out && ok || { bad "width 20"; cat /tmp/out; }
sh $D/width_switch.sh > /tmp/out 2>&1; [ "`v HOTSPOT_WIDTH`" = 40 ] && [ ! -f $A/hotspot_width ] && grep -q '^radio 40' /tmp/hs_calls && ok || bad "width back"
sh $D/width_switch.sh > /tmp/out 2>&1; [ "`cat $A/hotspot_width`" = 20 ] && ok || bad "width turned over"
: > /tmp/sim_noradio; sh $M HOTSPOT_WIDTH 20 > /tmp/out 2>&1; [ $? -ne 0 ] && grep -q 'restart the unit' /tmp/out && ok || bad "width not taken now"; rm -f /tmp/sim_noradio
echo 0 > /tmp/sim_hs; : > /tmp/hs_calls; sh $M HOTSPOT_CHANNEL 5 > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q 'when the hotspot is on' /tmp/out && ! grep -q '^radio' /tmp/hs_calls && ok || bad "channel with the hotspot off"; echo 1 > /tmp/sim_hs
for k in "HOTSPOT_CHANNEL 12" "HOTSPOT_CHANNEL x" "HOTSPOT_CHANNEL -1" "HOTSPOT_CHANNEL" "HOTSPOT_WIDTH 80" "HOTSPOT_WIDTH"; do sh $M $k > /dev/null 2>&1; [ $? -ne 0 ] && ok || bad "page refuses $k"; done
[ "`cat /tmp/sim_ch`" = 5 ] && ok || bad "refused ones change nothing"
[ `grep -c '^watch' /tmp/hs_calls` -le 1 ] && ok || bad "one watcher"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'chosen channel 5, width 20; running: 6 20' /tmp/out && ok || bad "status channel"
[ ! -f $A/aa_off ] && [ ! -f $A/cp_on ] && [ ! -f $A/autostart ] && ok || bad "page leaves the switches as set"
for k in "CAR_WIFI 1" "HOTSPOT 2" "NAME x" "ANDROID_AUTO"; do sh $M $k > /dev/null 2>&1; [ $? -ne 0 ] && ok || bad "page refuses $k"; done
{ echo 'ap_config={'; echo ' SSID="My Car"'; echo '}'; } > /tmp/uaputl.cfg; echo secret88 > /tmp/wlaa.key; sh $A/page.sh; [ "`v HOTSPOT_NAME`" = "My Car" ] && [ "`v HOTSPOT_PASSWORD`" = secret88 ] && ok || bad "page shows the hotspot"
: > /tmp/sim_nonew; sh $A/hotspot_new.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ ! -f /tmp/wlaa.hotspot_new ] && ok || bad "new hotspot refused"; rm -f /tmp/sim_nonew
sh $A/hotspot_new.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ -f $A/hotspot_before ] && v HOTSPOT_NAME | grep -q restart && ! grep -q secret88 /tmp/out && ok || bad "new hotspot"
sh $D/hotspot_old.sh > /dev/null 2>&1; [ $? -ne 0 ] && ok || bad "a second change waits for the restart"
rm -f /tmp/wlaa.hotspot_new; sh $D/hotspot_old.sh > /dev/null 2>&1; [ $? -eq 0 ] && [ -f /tmp/wlaa.hotspot_new ] && ok || bad "old hotspot back"
sh $D/hotspot_switch.sh > /tmp/out; grep -q 'off' /tmp/out && [ "`v HOTSPOT`" = 0 ] && sh $D/hotspot_switch.sh > /tmp/out && [ "`v HOTSPOT`" = 1 ] && ok || bad "hotspot row"
# hotspot, CarPlay switch, start by itself
fresh() { rm -rf /tmp/wlaa* /tmp/wcp* /tmp/devu-wlaa.so /tmp/mnt_args /tmp/hs_calls /tmp/sim_nochip; : > /tmp/aabt.started; }
fresh; st; st; sleep 1; [ "`grep -v state /tmp/hs_calls | sed -n 1p`" = on ] && [ `grep -c watch /tmp/hs_calls` -eq 1 ] && ok || { bad "hotspot on, one watcher"; cat /tmp/hs_calls; }
fresh; sh $D/cp_switch.sh > /tmp/out 2>&1; grep -q 'CarPlay (step 1): ON' /tmp/out && [ -f $A/cp_on ] && ok || bad "CarPlay on"
st; [ $? -eq 0 ] && grep -q 'CarPlay (step 1, no picture yet): Apple chip ok' /tmp/out && grep -q '^Android Auto: started' /tmp/out && ok || { bad "both start"; cat /tmp/out; }
st; [ `wc -l < /tmp/wcp_runs` -eq 1 ] && ok || bad "CarPlay helper starts once"
sh $D/wlaa_stop.sh > /dev/null; [ "`cat /tmp/wcp.ready`" = 0 ] && ok || bad "stop closes CarPlay"
st; [ "`cat /tmp/wcp.ready`" = 57342 ] && ok || bad "CarPlay after stop"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'CarPlay step 1: on, start by itself: off' /tmp/out && ok || { bad "status switches"; cat /tmp/out; }
fresh; : > /tmp/sim_nochip; st; [ $? -ne 0 ] && grep -q 'NO CHIP' /tmp/out && grep -q '^Android Auto: started' /tmp/out && ok || bad "no chip: Android Auto still starts"
fresh; sh $D/aa_switch.sh > /tmp/out 2>&1; grep -q 'Android Auto: OFF' /tmp/out; st; [ $? -eq 0 ] && [ ! -f /tmp/mnt_args ] && [ -f /tmp/wcp.ready ] && ok || bad "CarPlay alone"
fresh; sh $D/cp_switch.sh > /dev/null; st; [ $? -ne 0 ] && grep -q 'both switched off' /tmp/out && ! grep -qE '^(on|watch)' /tmp/hs_calls && ok || bad "both off"
sh $D/aa_switch.sh > /dev/null; [ ! -f $A/aa_off ] && [ ! -f $A/cp_on ] && ok || bad "switches back"
AABT_HOTSPOT_WAIT=0; export AABT_HOTSPOT_WAIT; AABT_SETTLE=0; AABT_PROVEN=0; export AABT_SETTLE AABT_PROVEN; : > /tmp/uaputl.cfg; mkdir -p /dev/io-usb; : > /dev/io-usb/io-usb
boot() { fresh; rm -f /tmp/aabt.started; $B > /dev/null 2>&1; sleep ${1:-2}; }
boot; sleep 1; [ ! -f /tmp/mnt_args ] && grep -q '^only the hotspot' /tmp/wlaa.boot && grep -q 'running on: 6 20' /tmp/wlaa.boot && [ `grep -c '^radio' /tmp/hs_calls` -eq 1 ] && [ `grep -c '^watch' /tmp/hs_calls` -eq 1 ] && ok || { bad "boot: the chosen channel and width, nothing else"; cat /tmp/wlaa.boot /tmp/hs_calls; }
mkdir -p /tmp/keep; mv $A/hotspot_channel $A/hotspot_width /tmp/keep/
boot; [ ! -f /tmp/mnt_args ] && [ ! -f /tmp/wlaa.boot ] && ok || bad "boot: nothing by itself unless switched on"
mv /tmp/keep/hotspot_* $A/
sh $D/boot_switch.sh > /tmp/out 2>&1; grep -q 'Start by itself: ON' /tmp/out && ok || bad "start by itself on"
boot; [ -f /tmp/mnt_args ] && grep -q '^started by itself' /tmp/wlaa.boot && [ "`cat /mnt/ota/aabt/boots`" = 0 ] && ok || { bad "boot start"; cat /tmp/wlaa.boot; }
$B > /tmp/o1 2>&1; sleep 1; [ `wc -l < /tmp/mnt_args` -eq 1 ] && ok || bad "second btstack start in a boot starts nothing"
mkdir -p /dev/ooc; echo swdl > /dev/ooc/startup; boot; [ ! -f /tmp/mnt_args ] && grep -q 'mode swdl' /tmp/wlaa.boot && ok || bad "boot in update mode"
echo normal > /dev/ooc/startup; AABT_PROVEN=20
boot; boot; boot; [ -f /tmp/mnt_args ] && [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || bad "three short starts counted"
boot; [ ! -f /tmp/mnt_args ] && grep -q 'three starts in a row' /tmp/wlaa.boot && ok || { bad "guard after three"; cat /tmp/wlaa.boot; }
sleep 20     # the earlier rounds put the count back to 0, as a unit that keeps running does
AABT_PROVEN=0; echo 3 > /mnt/ota/aabt/boots; sh $D/boot_switch.sh > /dev/null; sh $D/boot_switch.sh > /dev/null; boot; [ -f /tmp/mnt_args ] && ok || bad "off and on tries again"
: > $A/off; boot; [ ! -f /tmp/mnt_args ] && ok || bad "boot with the test off"; rm -f $A/off
rm -rf /mnt/ota/aabt; : > /mnt/ota/aabt; boot; [ ! -f /tmp/mnt_args ] && grep -q 'cannot keep count' /tmp/wlaa.boot && ok || bad "no count, no start"; rm -f /mnt/ota/aabt
boot; [ -f /mnt/ota/aabt/boots ] && ok || bad "count folder"
fresh
sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && is /tmp/s0 && [ ! -f $P ] && [ "`cat /tmp/sim_ch`" = 11 ] && grep -q 'channel back to 11' /tmp/out && ok || { bad "uninstall after use gives back the unit as it was"; cat /tmp/out; }
echo "aabt card, switches: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]; exit
fi
unit; rm $E; ready
grep -q AABT_OK $D/update_result.txt && $T/cmp -s $B $D/btstack_wrapper.sh && $T/cmp -s $E $D/aabt.esd && ok || { bad "update installs it all, menu screen too"; cat $D/update_result.txt; }
[ -f $CARD/_Swdlautorun.txt ] && [ ! -f $CARD/Swdlautorun.txt ] && ok || bad "autorun off"
for f in `sed -n 's|.*"/fs/sda0/\(aabt/[^"]*\)".*|\1|p' $E`; do [ -f $CARD/$f ] && ok || bad "menu names $f"; done
helper; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q '^Installed' /tmp/out && ok || { bad install; cat /tmp/out; }
$T/cmp -s $B $D/btstack_wrapper.sh && $T/cmp -s /mnt/app/eso/aabt/libaabt_probe.so $D/libaabt_probe.so && ok || bad "wrapper and library in place"
$T/cmp -s $B.aabt-factory $D/backup/btstack && ok || bad "factory copy and card backup"
$B -x 1 > /tmp/o1 2>/dev/null; $B -x 1 > /tmp/o2 2>/dev/null
grep -q 'libaabt_probe.so on=1 args=-x 1' /tmp/o1 && grep -q 'preload= on= args=-x 1' /tmp/o2 && ok || { bad "library on the first start only"; cat /tmp/o1 /tmp/o2; }
rm -f /tmp/aabt.started; sh $D/all_switch.sh > /dev/null; $B > /tmp/o1 2>/dev/null; grep -q 'preload= ' /tmp/o1 && ok || bad "off"
sh $D/all_switch.sh > /dev/null; $B > /tmp/o1 2>/dev/null; grep -q 'on=1' /tmp/o1 && ok || bad "on"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'test installed' /tmp/out && grep -q 'not started since' /tmp/out && ok || bad status
# start and stop: refusals first, and nothing on the unit changes
A=/mnt/app/eso/aabt; snap > /tmp/s2
st() { sh $D/wlaa_start.sh > /tmp/out 2>&1; }
rm -f /tmp/aabt.started; st; [ $? -ne 0 ] && [ ! -f /tmp/mnt_args ] && grep -q 'restart the unit first' /tmp/out && ok || bad "start before the restart"
: > /tmp/aabt.started; echo >> /sbin/io-usb; st; [ $? -ne 0 ] && [ ! -f /tmp/mnt_args ] && ok || bad "start on another USB program"
head -c 130979 /dev/zero > /sbin/io-usb; : > /tmp/sim_nomount; st; [ $? -ne 0 ] && [ ! -f /tmp/wlaa.loaded ] && ok || bad "driver refused"
rm -f /tmp/sim_nomount /tmp/mnt_args; st; [ $? -eq 0 ] && grep -q '^Android Auto: started' /tmp/out && grep -q '^Hotspot: on' /tmp/out && ! grep -q CarPlay /tmp/out && ok || { bad start; cat /tmp/out; }
grep -q -- '-T io-usb -o ioport=0,irq=0,apif=uap0,apport=7501 /tmp/devu-wlaa.so /dev/io-usb/io-usb' /tmp/mnt_args && ok || { bad "mount options"; cat /tmp/mnt_args; }
st; grep -q 'already running' /tmp/out && [ `wc -l < /tmp/mnt_args` -eq 1 ] && ok || bad "start twice loads once"
sh $D/wlaa_stop.sh > /dev/null; [ -f /tmp/wlaa.off ] && ok || bad stop
sh $D/status.sh > /tmp/out 2>&1; grep -q 'wireless: stopped' /tmp/out && ok || bad "status stopped"
st; grep -q 'on again' /tmp/out && [ ! -f /tmp/wlaa.off ] && [ `wc -l < /tmp/mnt_args` -eq 1 ] && ok || bad "start after stop"
echo "RESULT: stopped until the next restart" > /tmp/wlaa.log; st; [ $? -ne 0 ] && ok || bad "start after three failures"
is /tmp/s2 && ok || bad "start and stop leave the unit's files alone"
sleep 1; [ "`cat /tmp/wlaa_helper`" = mlan0 ] && [ "`cat /tmp/wlaa.wifi_mode`" = paused ] && ok || bad "Wi-Fi helper started once, paused"
sh $D/wifi_next.sh > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q 'from now on' /tmp/out && [ "`cat /tmp/wlaa.wifi_mode`" = off ] && [ "`cat $A/wifi_mode`" = off ] && ok || bad "Wi-Fi mode at once"
rm -f /tmp/wlaa* /tmp/devu-wlaa.so; sh $D/wifi_next.sh > /tmp/out 2>&1; grep -q 'next START' /tmp/out && [ ! -f /tmp/wlaa.wifi_mode ] && ok || bad "Wi-Fi mode before the start"
st; [ "`cat /tmp/wlaa.wifi_mode`" = normal ] && ok || bad "Wi-Fi mode kept"
sh $D/wifi_next.sh > /dev/null; [ "`cat $A/wifi_mode`" = paused ] && ok || bad "Wi-Fi mode round"; sh $D/wifi_mode.sh normal > /dev/null
sh $D/wifi_mode.sh nonsense > /dev/null 2>&1; [ $? -ne 0 ] && [ "`cat $A/wifi_mode`" = normal ] && ok || bad "Wi-Fi mode refused"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'own Wi-Fi: normal' /tmp/out && ok || bad "status Wi-Fi"
rm -rf /tmp/wlaa* /tmp/wcp* /tmp/devu-wlaa.so
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s $B.aabt-factory $D/backup/btstack && ok || bad "install twice"
sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && is /tmp/s0 && ok || { bad "uninstall gives back the unit as it was"; cat /tmp/out; }
sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && is /tmp/s0 && ok || bad "uninstall twice"
# the factory copy on the unit lost: the card's is used
unit; sh $D/install.sh > /dev/null 2>&1; rm $B.aabt-factory; sh $D/uninstall.sh > /dev/null 2>&1; is /tmp/s0 && ok || bad "uninstall from the card backup"
# both lost: nothing is touched
unit; sh $D/install.sh > /dev/null 2>&1; rm -r $B.aabt-factory $D/backup; snap > /tmp/s2; sh $D/uninstall.sh > /dev/null 2>&1; [ $? -ne 0 ] && is /tmp/s2 && ok || bad "no factory copy anywhere"
# UNINSTALL marker, no menu needed
unit; echo x >> $B; snap > /tmp/s1; ready; grep -q "NOT INSTALLED" $D/update_result.txt && is /tmp/s1 && ok || bad "update on another btstack changes nothing"
unit; sh $D/install.sh > /dev/null 2>&1; : > $D/UNINSTALL.txt; ready; is /tmp/s0 && ok || { bad "marker uninstall"; cat $D/update_result.txt; }
# slot 2
unit /fs/sdb0; ready; grep -q '"/fs/sdb0/aabt/install.sh"' $E && ! grep -q sda0/ $E && ok || bad "slot 2 menu"
sh $D/install.sh > /dev/null 2>&1; grep -q '"/fs/sdb0/aabt/status.sh"' $E && ! grep -q sda0/ $E && ok || bad "slot 2 install"
# refusals and failures: the unit stays as it was
no() { sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && ! grep -q '^Installed' /tmp/out && is /tmp/s1 && ok || { bad "$1"; cat /tmp/out; }; }
unit; echo "Current train = 'MHI2_ER_VWG11_K3342'" > /net/rcc/dev/shmem/version.txt; no "other train"
unit; echo x >> $B; snap > /tmp/s1; no "other btstack"
unit; rm $D/libaabt_probe.so; no "missing library"
unit; rm $D/devu-wlaa.so; no "missing driver"
unit; rm $D/wlaa_wifi; no "missing Wi-Fi helper"
unit; rm $D/wcp_bt; no "missing CarPlay helper"
unit; rm $D/boot.sh; no "missing boot script"
unit; rm $D/hotspot_radio.sh; no "missing channel script"
unit; rm $D/mib2h-wireless.msd; no "missing page section"
unit; echo 1000 > /tmp/sim_free; no "no room"
mv /bin/cp /bin/cp.sim
fakecp() { { echo '#!/bin/sh'; echo 'for a; do l=$a; done'; echo "case \"\$l\" in $1) echo x > \"\$l\"; exit 1 ;; esac"; echo 'exec /bin/cp.sim "$@"'; } > /bin/cp; chmod 755 /bin/cp; }
for c in '*/backup/btstack' '*.aabt-factory.new' '*/unit.conf.new' '*/devu-wlaa.so.new' '*/wlaa_wifi.new' '*/wlaa_hotspot.new' '*/wcp_bt.new' '*/boot.sh.new' '*/page_set.sh.new' '*/hotspot_radio.sh.new' '*/lib_app_mount.sh.new' '*/libaabt_probe.so.new' '*.aabt-new'; do
    /bin/cp.sim /bin/cp.sim /bin/cp; unit; fakecp "$c"; no "copy fails: $c"; done
echo "aabt card: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]
