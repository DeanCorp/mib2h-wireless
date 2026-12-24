#!/bin/bash
# Builds the wireless Android Auto Bluetooth test (step 2a) into
# dist/aabt-step2/ (copy its CONTENTS to the card root) and a zip beside it.
# TEST ONLY, P4521 Golf. Never part of a release build.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
cc -Wall -Wextra -o build/aabt_host_test experiments/wireless_direct/aabt_host_test.c -lpthread
build/aabt_host_test; rm -f /tmp/aabt.log
sh tools/docker_image.sh qnx65-armv7-toolchain:8.5
docker run --rm --platform=linux/amd64 -v "$ROOT":/work -w /work qnx65-armv7-toolchain:8.5 bash -c '
  export PATH=/opt/qnx650/host/linux/x86/usr/bin:$PATH QNX_HOST=/opt/qnx650/host/linux/x86 QNX_TARGET=/opt/qnx650/target/qnx6
  P=arm-unknown-nto-qnx6.5.0eabi; set -e; mkdir -p build/aabt
  $P-gcc -O2 -Wall -Wextra -Werror -shared -fPIC experiments/wireless_direct/aabt_probe.c \
      -Wl,--exclude-libs,ALL -lsocket -o build/aabt/libaabt_probe.so
  $P-strip --strip-debug build/aabt/libaabt_probe.so'
OUT=dist/aabt-step2; rm -rf "$OUT"; mkdir -p "$OUT/aabt"
mkdir -p "$OUT/aabt/GEM"
cp -R experiments/wireless_direct/card/. "$OUT/aabt/"; mv "$OUT/aabt/aabt.esd" "$OUT/aabt/GEM/aabt.esd"
cp "$OUT/aabt/GEM/aabt.esd" scripts/lib_app_mount.sh build/aabt/libaabt_probe.so "$OUT/aabt/"
cp experiments/wireless_direct/README.md "$OUT/aabt/README.md"
M="$OUT/aabt/to uninstall, move this file up one folder"; mkdir -p "$M"
printf 'While UNINSTALL.txt is in the aabt folder, the update from this card\r\nREMOVES the Bluetooth test. Move it back here afterwards.\r\n' > "$M/UNINSTALL.txt"
: > "$OUT/Swdlautorun.txt"
python3 tools/check_scripts.py "$OUT/aabt"
python3 tools/unit_shell_lint.py "$OUT/aabt"
python3 experiments/wireless_direct/make_metainfo.py "$OUT" "$(date +%y%m%d%H%M)"
docker run --rm --platform linux/amd64 -v "$ROOT":/w:ro mib-unit-sim:3 sh /w/experiments/wireless_direct/card_test.sh
(cd "$OUT" && rm -f ../aabt-step2.zip && zip -qr -X ../aabt-step2.zip . -x '*.DS_Store')
ls -l "$OUT/aabt" dist/aabt-step2.zip
