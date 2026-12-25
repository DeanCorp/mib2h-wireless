#!/bin/sh
# Everything of this test off from the next restart (the factory Bluetooth runs), or on again.
if [ -f /mnt/app/eso/aabt/off ]; then F=on.sh; else F=off.sh; fi
sh "`dirname "$0"`/$F"
