#!/bin/sh
# The car's own Wi-Fi: the next of normal, paused, off. See wifi_mode.sh.
case "`cat /mnt/app/eso/aabt/wifi_mode 2>/dev/null`" in
    normal) N=paused ;;
    off) N=normal ;;
    *) N=off ;;
esac
sh "`dirname "$0"`/wifi_mode.sh" $N
