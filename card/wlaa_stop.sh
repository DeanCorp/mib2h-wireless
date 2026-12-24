#!/bin/sh
# Wireless Android Auto: STOP. The virtual phone is unplugged and the driver goes
# quiet; it is never unloaded from a running USB system. A restart clears it.
if [ ! -f /tmp/wlaa.loaded ]; then echo "Not running."; exit 0; fi
: > /tmp/wlaa.off
echo "Stopped."
