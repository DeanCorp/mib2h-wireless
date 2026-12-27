#!/bin/bash
# reconnect/package.sh <Reconnect.jar> <new card folder>: the test card. It holds changed firmware classes: never in git.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd); R=$(dirname "$H"); JAR=$1; O=$2
[ ! -e "$O" ] || { echo "use a new folder"; exit 1; }
mkdir -p "$O/reconn"; cp -R "$H"/card/* "$O/reconn/"
[ -s "$JAR" ] || { echo "no jar"; exit 1; }
cp "$JAR" "$O/reconn/Reconnect.jar"; wc -c < "$JAR" | awk '{ print $1 }' > "$O/reconn/JAR_SIZE"; cp "$R/scripts/lsd_jar.sh" "$R/scripts/lib_app_mount.sh" "$O/reconn/"
for m in UNINSTALL LOG_ONLY; do mkdir -p "$O/reconn/options, move the file up one folder"; done
printf 'While this file is in the reconn folder, the software update from this card REMOVES Reconnect.\r\n' > "$O/reconn/options, move the file up one folder/UNINSTALL.txt"
printf 'While this file is in the reconn folder, the software update installs only the log:\r\nthe unit behaves as from the factory. Remove it and run the update again for the patch.\r\n' > "$O/reconn/options, move the file up one folder/LOG_ONLY.txt"
cp "$H/README.txt" "$O/README.txt"
: > "$O/Swdlautorun.txt"
python3 "$R/tools/check_scripts.py" "$H/card"
python3 "$R/tools/unit_shell_lint.py" "$H/card"
python3 "$R/tools/unit_tool_options.py" "$H/card"
CARD_PKG=reconn CARD_NAME=Reconnect python3 "$R/make_metainfo.py" "$O" "$(date +%y%m%d%H%M)"
