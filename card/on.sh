#!/bin/sh
# Wireless Android Auto test: ON again from the next start.
. "`dirname "$0"`/lib_app_mount.sh"
trap app_mount_finish EXIT
mount -uw "$APP_MOUNT" 2>/dev/null && APP_WRITABLE=1 && rm -f /mnt/app/eso/aabt/off && echo "On from the next restart." || echo "Could not switch on."
