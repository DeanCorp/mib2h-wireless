#!/bin/bash
# Runs on the computer: stores the car hotspot's password on the unit for the
# wireless test. The password is not shown, logged or put on a command line, and
# it is checked against the key the car itself uses before anything is written.
#   AABT_SSH="ssh <options> root@<car>" bash set_key.sh
set -euo pipefail
: "${AABT_SSH:?set AABT_SSH to the ssh command for the car}"
PX='PATH=$PATH:/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/usr/bin;'
CFG=$($AABT_SSH "$PX cat /tmp/uaputl.cfg" 2>/dev/null </dev/null) || { echo "Cannot reach the car."; exit 1; }
printf "Password of the car's hotspot (not shown): "
IFS= read -rs PW; echo
CFG="$CFG" PW="$PW" python3 -I - <<'PY' || exit 1
import hashlib, os, re, sys
cfg, pw = os.environ["CFG"], os.environ["PW"]
def val(k):
    m = re.search(r"(?m)^\s*%s=(.*?)\s*$" % k, cfg)
    return m.group(1).strip('"') if m else ""
ssid, psk = val("SSID"), val("PSK")
if not 8 <= len(pw) <= 63: sys.exit("A hotspot password has 8 to 63 characters. Nothing changed.")
if not ssid or len(psk) != 64: sys.exit("The car's hotspot settings were not found. Is the hotspot on? Nothing changed.")
if hashlib.pbkdf2_hmac("sha1", pw.encode(), ssid.encode(), 4096, 32).hex() != psk.lower():
    sys.exit("That is not the password of the car's hotspot. Nothing changed.")
print("The password is right.")
PY
printf '%s\n' "$PW" | $AABT_SSH "$PX F=/mnt/app/eso/aabt/hotspot_password; mount -uw /mnt/app && [ -d /mnt/app/eso/aabt ] && ( umask 077; cat > \$F ); N=\`wc -c < \$F\`; sync; mount -ur /mnt/app; echo stored \$N" 2>/dev/null |
    awk -v want=$(( $(printf '%s' "$PW" | wc -c) + 1 )) '$1 == "stored" && $2 == want { ok = 1 } END { print ok ? "Stored on the unit." : "NOT stored: try again."; exit !ok }'
