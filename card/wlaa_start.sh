#!/bin/sh
# Wireless Android Auto: START, until the next restart. Loads the virtual USB
# phone into the unit's USB system; the Bluetooth half then offers the service.
# Nothing is written to the unit. Log: /tmp/wlaa.log.
PATH=$PATH:/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/usr/bin
export PATH
A=/mnt/app/eso/aabt
SO=/tmp/devu-wlaa.so
if [ ! -f $A/unit.conf ] || [ ! -f $A/devu-wlaa.so ]; then echo "Not installed: use Install first, then restart."; exit 1; fi
. $A/unit.conf
if [ -f $A/off ]; then echo "The test is OFF: use Test ON, then restart."; exit 1; fi
if [ ! -f /tmp/aabt.started ]; then echo "Installed, but not running yet: restart the unit first."; exit 1; fi
# The car's own Wi-Fi: normal, paused (while a phone is connected) or off.
wifi_helper()
{
    if [ ! -f $A/wlaa_wifi ] || [ -z "$STA_IF" ]; then return 0; fi
    if [ -f $A/wifi_mode ]; then cat $A/wifi_mode > /tmp/wlaa.wifi_mode; else echo paused > /tmp/wlaa.wifi_mode; fi
    if [ ! -f /tmp/wlaa.wifi_helper ]; then
        : > /tmp/wlaa.wifi_helper
        $A/wlaa_wifi $STA_IF < /dev/null > /dev/null 2>&1 &
    fi
    return 0
}
if [ -f /tmp/wlaa.loaded ]; then
    if grep -q "stopped until the next restart" /tmp/wlaa.log 2>/dev/null; then
        echo "It stopped after three failed starts: restart the unit to try again."; exit 1
    fi
    if [ -f /tmp/wlaa.off ]; then rm -f /tmp/wlaa.off; echo "On again."; else echo "Already running."; fi
    exit 0
fi
SZ=`wc -c < /sbin/io-usb 2>/dev/null | sed 's/ //g'`
if [ "$SZ" != "$IOUSB_SIZE" ]; then echo "The USB program is $SZ bytes, not $IOUSB_SIZE. Nothing started."; exit 1; fi
cp $A/devu-wlaa.so $SO 2>/dev/null
S1=`wc -c < $A/devu-wlaa.so | sed 's/ //g'`
S2=`wc -c < $SO 2>/dev/null | sed 's/ //g'`
if [ "$S1" != "$S2" ]; then rm -f $SO; echo "Could not copy the driver to memory. Nothing started."; exit 1; fi
rm -f /tmp/wlaa.ready /tmp/wlaa.off /tmp/wlaa.session /tmp/wlaa.active /tmp/wlaa.phone
: > /tmp/wlaa.loaded
if ! mount -T io-usb -o "ioport=0,irq=0,apif=$AP_IF,apport=$AP_PORT" $SO $USB_NODE; then
    rm -f /tmp/wlaa.loaded; echo "The USB system did not take the driver. Nothing started."; exit 1
fi
wifi_helper
n=0
while [ ! -f /tmp/wlaa.ready ] && [ $n -lt 8 ]; do sleep 1; n=$((n+1)); done
if [ -f /tmp/wlaa.ready ]; then
    echo "Started. Unplug the phone, and switch on the hotspot in the Wi-Fi menu."
    echo "Leave the phone unlocked with Bluetooth and Wi-Fi on."
    echo "FIRST TIME: wait a minute, then open the App menu on the unit"
    echo "and pick 'Android Auto wireless'. Later it starts by itself."
    echo "The car's own Wi-Fi: `cat /tmp/wlaa.wifi_mode 2>/dev/null`"
else
    echo "Loaded, but not listening yet: is the hotspot on? See Status."
fi
exit 0
