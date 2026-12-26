#!/bin/bash
# Builds the wireless Android Auto Bluetooth test (step 2b) into
# dist/aabt-step2b/ (copy its CONTENTS to the card root) and a zip beside it.
# TEST ONLY, trains in card/units/. Never part of a release build.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
mkdir -p build
sh tests/guards.sh
bash tests/lsd_jar_test.sh | tail -1
cc -Wall -Wextra -o build/aabt_host_test aabt_host_test.c -lpthread
build/aabt_host_test; rm -f /tmp/aabt.log
bash wlaa_test.sh build/wlaa_test & HOST=$!    # beside the cross build
python3 -I wlaa_wifi_test.py & WIFI=$!
need() { docker image inspect "$1" > /dev/null 2>&1 || sh tools/docker_image.sh "$@"; }
need qnx65-armv7-toolchain:8.5              # not built here: see CONTRIBUTING.md
need mib-unit-sim:3 tests/unit_sim
docker run --rm --platform=linux/amd64 -v "$ROOT":/work -w /work qnx65-armv7-toolchain:8.5 bash -c '
  export PATH=/opt/qnx650/host/linux/x86/usr/bin:$PATH QNX_HOST=/opt/qnx650/host/linux/x86 QNX_TARGET=/opt/qnx650/target/qnx6
  P=arm-unknown-nto-qnx6.5.0eabi; set -e; mkdir -p build/aabt
  $P-gcc -O2 -Wall -Wextra -Werror -shared -fPIC aabt_probe.c \
      -Wl,--exclude-libs,ALL -lsocket -o build/aabt/libaabt_probe.so
  E=.
  $P-gcc -std=gnu11 -c $E/wlaa_ddk_check.c -o /dev/null
  $P-gcc -O2 -Wall -Wextra -Werror -shared -fPIC -fvisibility=hidden $E/wlaa_usb.c \
      -Wl,--exclude-libs,ALL -lsocket -o build/aabt/devu-wlaa.so
  $P-gcc -O2 -Wall -Wextra -Werror $E/wlaa_wifi.c -lsocket -o build/aabt/wlaa_wifi
  $P-gcc -O2 -Wall -Wextra -Werror $E/wlaa_hotspot.c -lsocket -o build/aabt/wlaa_hotspot
  $P-gcc -O2 -std=gnu99 -Wall -Wextra -Werror -Wno-unused-parameter -I$E/iap2 $E/wcp_bt.c $E/iap2/iap2_link.c $E/iap2/iap2_msg.c \
      $E/iap2/iap2_auth.c $E/iap2/iap2_ident.c $E/iap2/mfi_signer.c $E/iap2/mfi_i2c_qnx.c -lsocket -o build/aabt/wcp_bt
  $P-strip --strip-debug build/aabt/libaabt_probe.so build/aabt/devu-wlaa.so build/aabt/wlaa_wifi build/aabt/wlaa_hotspot build/aabt/wcp_bt
  for f in wlaa_wifi wlaa_hotspot wcp_bt; do echo "$f needs:" `$P-readelf -d build/aabt/$f | sed -n "s/.*NEEDED.*\[\(.*\)\]/\1/p"`; done
  for f in libaabt_probe devu-wlaa; do echo "$f needs:" `$P-readelf -d build/aabt/$f.so | sed -n "s/.*NEEDED.*\[\(.*\)\]/\1/p"`; done
  echo "exports:" `$P-nm -D --defined-only build/aabt/devu-wlaa.so | sed "s/.* //"`
  $P-nm -D --undefined-only build/aabt/devu-wlaa.so | sed "s/.* //" > build/aabt/devu-wlaa.undef'
python3 -I tools/exe_check.py build/aabt/libaabt_probe.so build/aabt/devu-wlaa.so build/aabt/wlaa_wifi build/aabt/wlaa_hotspot build/aabt/wcp_bt
wait $HOST; wait $WIFI      # the driver test is about timing: the next ones start after it
python3 -I wlaa_hotspot_test.py & HOT=$!
bash wcp_test.sh build/wcp_test & WCP=$!
OUT=dist/aabt-step2b; rm -rf "$OUT"; mkdir -p "$OUT/aabt"
mkdir -p "$OUT/aabt/GEM"
cp -R card/. "$OUT/aabt/"; mv "$OUT/aabt/aabt.esd" "$OUT/aabt/GEM/aabt.esd"
cp "$OUT/aabt/GEM/aabt.esd" scripts/lib_app_mount.sh build/aabt/libaabt_probe.so build/aabt/devu-wlaa.so build/aabt/wlaa_wifi build/aabt/wlaa_hotspot build/aabt/wcp_bt "$OUT/aabt/"
cp page/mib2h-wireless.* "$OUT/aabt/"
cp scripts/lsd_jar.sh "$OUT/aabt/cp/"
# CarPlay's receiver (menu/README.md): only when its folder is given. None of these files is in this repository.
ZIP=aabt-step2b
if [ -n "${RECEIVER:-}" ]; then
    (cd "$RECEIVER" && shasum -a 256 -c "$ROOT/menu/receiver.sha256")
    cp "$RECEIVER/airplayd" "$RECEIVER/wlcpd" "$RECEIVER/wlcp-bonjour" "$OUT/aabt/cp/"
    mkdir -p "$OUT/aabt/cp/menu"; cp build/menu/eu.jar build/menu/us.jar "$OUT/aabt/cp/menu/"
    cp -R "$RECEIVER/LICENSES" "$OUT/aabt/cp/LICENSES"; cp menu/SOURCE.txt "$OUT/aabt/cp/LICENSES/"
    ZIP=mib2h-wireless-carplay-test
fi
# the page's index is made by mib-settings' own tool: the one in page/ must be what it makes now
MSET=${MSET_REPO:-$ROOT/../mib-settings}
if [ -f "$MSET/tools/msd.py" ]; then
    python3 -I "$MSET/tools/msd.py" page/mib2h-wireless.msd build/aabt/page
    cmp build/aabt/page/mib2h-wireless.idx page/mib2h-wireless.idx
fi
cp README.md "$OUT/aabt/README.md"
M="$OUT/aabt/to uninstall, move this file up one folder"; mkdir -p "$M"
printf 'While UNINSTALL.txt is in the aabt folder, the update from this card\r\nREMOVES the wireless test. Move it back here afterwards.\r\n' > "$M/UNINSTALL.txt"
: > "$OUT/Swdlautorun.txt"
python3 tools/check_scripts.py "$OUT/aabt"
python3 tools/unit_shell_lint.py "$OUT/aabt"
python3 tools/unit_tool_options.py "$OUT/aabt"
cp iap2/LICENSE "$OUT/aabt/LICENSE-GPL3.txt"
python3 make_metainfo.py "$OUT" "$(date +%y%m%d%H%M)"
docker run --rm --platform linux/amd64 -v "$ROOT":/w:ro mib-unit-sim:3 sh /w/card_test.sh switches & SW=$!
docker run --rm --init --platform linux/amd64 -v "$ROOT":/w:ro mib-unit-sim:3 sh /w/card_test.sh carplay & CPT=$!
docker run --rm --platform linux/amd64 -v "$ROOT":/w:ro mib-unit-sim:3 sh /w/card_test.sh trains & TRN=$!
docker run --rm --platform linux/amd64 -v "$ROOT":/w:ro mib-unit-sim:3 sh /w/card_test.sh
wait $SW; wait $CPT; wait $TRN
wait $HOT; wait $WCP
(cd "$OUT" && rm -f "../$ZIP.zip" && zip -qr -X "../$ZIP.zip" . -x '*.DS_Store')
ls -l "$OUT/aabt" "dist/$ZIP.zip"
