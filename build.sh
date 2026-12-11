#!/bin/bash
# Builds the wireless Android Auto Bluetooth test (step 1) into
# dist/aabt-step1/ (copy its CONTENTS to the card root) and a zip beside it.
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
python3 -I tools/check_scripts.py experiments/wireless_direct/card/*.sh
OUT=dist/aabt-step1; rm -rf "$OUT"; mkdir -p "$OUT/aabt"
cp experiments/wireless_direct/card/* scripts/lib_app_mount.sh build/aabt/libaabt_probe.so "$OUT/aabt/"
cp experiments/wireless_direct/README.md "$OUT/aabt/README.md"
(cd "$OUT" && rm -f ../aabt-step1.zip && zip -qr ../aabt-step1.zip aabt)
ls -l "$OUT/aabt" dist/aabt-step1.zip
