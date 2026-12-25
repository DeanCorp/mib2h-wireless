#!/bin/sh
# Wireless test: STOP. The virtual phone is unplugged and the driver goes quiet;
# it is never unloaded from a running USB system. CarPlay takes no new iPhone.
# A restart clears it.
if [ ! -f /tmp/wlaa.loaded ] && [ ! -f /tmp/wcp.started ]; then echo "Not running."; exit 0; fi
if [ -f /tmp/wlaa.loaded ]; then : > /tmp/wlaa.off; fi
if [ -f /tmp/wcp.ready ]; then echo 0 > /tmp/wcp.ready; fi
: > /tmp/wcp.stop        # step 2: its programs end
echo "Stopped."
exit 0
