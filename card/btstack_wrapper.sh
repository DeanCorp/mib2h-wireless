#!/bin/sh
# Wireless Android Auto test, step 1 (aabt). Installed as
# /mnt/app/eso/bin/apps/btstack by aabt/install.sh; the factory program is
# btstack.aabt-factory beside it. Only the FIRST btstack start of each boot
# gets the test library: any restart in the same boot (a crash, the
# launcher's Bluetooth reset) runs the factory program untouched. Also
# untouched: the off switch, a missing library, a factory file of another size.
F=/mnt/app/eso/bin/apps/btstack.aabt-factory
L=/mnt/app/eso/aabt/libaabt_probe.so
if [ -f /tmp/aabt.started ] || [ -f /mnt/app/eso/aabt/off ] || [ ! -f "$L" ]; then
    exec "$F" "$@"
fi
: > /tmp/aabt.started
SZ=`wc -c < "$F" 2>/dev/null | sed 's/ //g'`
if [ "$SZ" != 1846503 ]; then
    exec "$F" "$@"
fi
AABT_ON=1
export AABT_ON
if [ -n "$LD_PRELOAD" ]; then LD_PRELOAD="$L:$LD_PRELOAD"; else LD_PRELOAD="$L"; fi
export LD_PRELOAD
exec "$F" "$@"
