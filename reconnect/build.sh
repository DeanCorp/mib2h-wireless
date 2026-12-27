#!/bin/bash
# reconnect/build.sh <converted P4521 lsd.jar (jxe2jar 9eeb45bb)> <new output folder>
#   ASM_DIR=<asm 9.7 jars>. The jar holds changed firmware classes: it never goes into this repository.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd); STOCK=$1; W=$2; : "${ASM_DIR:?}"
[ ! -e "$W" ] || { echo "use a new output folder"; exit 1; }
mkdir -p "$W"/{stock,helper,tools,patched,test}; W=$(cd "$W" && pwd)
CP="$ASM_DIR/asm-9.7.jar:$ASM_DIR/asm-tree-9.7.jar:$ASM_DIR/asm-analysis-9.7.jar"
P=de/vw/mib/asl/internal/smartphoneintegration/target
unzip -q "$STOCK" "$P/DSIHandler.class" "$P/ASLEventHandler.class" "$P/ASLHandler.class" "${P%target}common/SmartPhoneIntegrationGlobalProperyAccessor.class" -d "$W/stock"
javac --release 8 -g:none -Xlint:-options -nowarn -cp "$STOCK" -d "$W/helper" "$H"/src/org/mib2h/reconnect/*.java
javac -g:none -nowarn -cp "$CP" -d "$W/tools" "$H"/tools/*.java
java -cp "$W/tools:$CP" PatchReconnect "$W/stock" "$W/helper" "$W/patched"
python3 -I - "$W/patched" "$W/Reconnect.jar" <<'PY'
import hashlib, pathlib, struct, sys, zipfile
root, out = pathlib.Path(sys.argv[1]), sys.argv[2]
with zipfile.ZipFile(out, "x") as z:
    for n, d in [("META-INF/MANIFEST.MF", b"Manifest-Version: 1.0\n\n")] + [(p.relative_to(root).as_posix(), p.read_bytes()) for p in sorted(root.rglob("*.class"))]:
        assert not n.endswith(".class") or struct.unpack(">H", d[6:8])[0] == 46, n
        i = zipfile.ZipInfo(n, date_time=(1980, 1, 1, 0, 0, 0)); i.compress_type = zipfile.ZIP_DEFLATED; i.create_system = 3; i.external_attr = 0o100644 << 16
        z.writestr(i, d)
print("Reconnect.jar", hashlib.sha256(open(out, "rb").read()).hexdigest())
PY
java -cp "$W/tools:$CP" RefCheck "$STOCK" "$W/Reconnect.jar"
java -cp "$W/tools:$CP" Verify "$W/patched" "$STOCK" $(find "$W/patched" -name '*.class' | LC_ALL=C sort)
javac -nowarn -Xlint:-options -cp "$STOCK" -d "$W/test" "$H"/test/*.java 2>&1 | grep -v "warning\|Unsafe\|\^\|^ " || true
java -cp "$W/test:$STOCK" TestReconnect stock "$W/log_stock"
java -Xverify:all -cp "$W/test:$W/Reconnect.jar:$STOCK" TestReconnect logonly "$W/log_only"
java -Xverify:all -cp "$W/test:$W/Reconnect.jar:$STOCK" TestReconnect patched "$W/log_patched"
echo RECONNECT_BUILD_OK
