#!/bin/bash
# Host tests of the CarPlay step: plain, and with the address checker, side by side.
cd "$(dirname "$0")" || exit 1
O=${1:-../../build/wcp_test}; mkdir -p "$O"
one() {
    local f="" D="/tmp/wcp_test_$1"; [ "$1" = plain ] || f="-fsanitize=$1"
    for s in iap2/iap2_link iap2/iap2_msg iap2/iap2_auth iap2/iap2_ident; do
        cc -g -O1 $f -Iiap2 -c $s.c -o "$O/$1_$(basename $s).o" || return 1
    done
    cc -g -O1 -Wall -Wextra -Wno-pointer-to-int-cast $f -Iiap2 -DWLAA_DIR="\"$D\"" -DAP_CFG="\"$D/cfg\"" -DAP_KEY="\"$D/key\"" -DUAPUTL="\"$D/uap\"" -DIAP2_CFG="\"$D/iap2.cfg\"" \
        -o "$O/t_$1" wcp_bt_test.c "$O/$1_"*.o -lpthread && "$O/t_$1"
}
one plain > "$O/plain.log" 2>&1 & a=$!
one address > "$O/address.log" 2>&1 & b=$!
rc=0; wait $a || rc=1; wait $b || rc=1
for m in plain address; do echo "$m: $(tail -1 "$O/$m.log")"; done
exit $rc
