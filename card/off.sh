#!/bin/sh
# Wireless Android Auto test: OFF from the next start (factory btstack).
. "`dirname "$0"`/lib_app_mount.sh"
trap app_mount_finish EXIT
mount -uw "$APP_MOUNT" 2>/dev/null && APP_WRITABLE=1 && : > /mnt/app/eso/aabt/off && echo "Off from the next restart." || echo "Could not switch off."
