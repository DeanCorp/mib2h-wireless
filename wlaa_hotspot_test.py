#!/usr/bin/env python3
"""Host test of wlaa_hotspot.c with a stand-in for the unit's settings tool."""
import hashlib, os, pathlib, subprocess, sys, tempfile, time
here = pathlib.Path(__file__).resolve().parent
t = pathlib.Path(tempfile.mkdtemp(prefix="wlaa_hs_"))
n = 0
def ok(c, what):
    global n
    if not c: sys.exit("wlaa_hotspot test: FAIL " + what)
    n += 1
(t / "pc").write_text(f"""#!/bin/sh
echo "$*" >> {t}/calls
[ -f {t}/hang ] && exec sleep 30
case "$1" in
i:28836065:41) if [ -n "$2" ]; then [ -f {t}/stuck ] || echo "$2" > {t}/sw; else cat {t}/sw 2>/dev/null; fi ;;
s:28836065:39) cat {t}/pw 2>/dev/null ;;
b:1062713629:2) cat {t}/blob 2>/dev/null ;;
esac
exit 0
"""); (t / "pc").chmod(0o755)
exe = t / "hs"
subprocess.run(["cc", "-Wall", "-Wextra", "-Werror", "-o", exe, here / "wlaa_hotspot.c", f'-DWLAA_DIR="{t}"', f'-DPC="{t}/pc"',
                f'-DAP_CFG="{t}/cfg"', f'-DAP_KEY="{t}/key"', f'-DHAND_PASSWORD="{t}/hand"', "-DPC_WAIT=3"], check=True)
run = lambda m: subprocess.run([exe, m], capture_output=True, text=True)
key, SSID = t / "key", "My Golf_4711"
def cfg(pw, ssid=SSID, upper=False):
    k = hashlib.pbkdf2_hmac("sha1", pw.encode(), ssid.encode(), 4096, 32).hex()
    (t / "cfg.new").write_text(f'ap_config={{\n Channel=11,4\n SSID="{ssid}"\n AP_MAC=02:00:00:00:00:01\n PSK={k.upper() if upper else k}\n}}\n')
    os.replace(t / "cfg.new", t / "cfg")
# the switch
r = run("on"); ok(r.returncode == 1 and "does not say" in r.stdout and " 1\n" not in (t / "calls").read_text(), "no answer: nothing written")
(t / "sw").write_text("1\n"); (t / "calls").unlink(); r = run("on")
ok(r.returncode == 0 and "Hotspot: on." in r.stdout and " 1\n" not in (t / "calls").read_text(), "already on: nothing written")
(t / "sw").write_text("0\n"); r = run("on"); ok(r.returncode == 0 and "now on" in r.stdout and (t / "sw").read_text() == "1\n", "off: switched on")
(t / "sw").write_text("7\n"); r = run("on"); ok(r.returncode == 1 and (t / "sw").read_text() == "7\n", "odd value left alone")
# the password
ok(run("find").returncode == 1 and not key.exists(), "no hotspot file")
for pw in ("abcdefgh", "s3cret pass", "x" * 63):
    cfg(pw, upper=pw[0] == "s"); (t / "pw").write_text(pw + "\n")
    ok(run("find").returncode == 0 and key.read_text() == pw and key.stat().st_mode & 0o777 == 0o600, "current password")
cfg("the new one"); ok(run("find").returncode == 1 and not key.exists(), "old password refused and removed")
(t / "pw").unlink()
raw = b'\x01\x00{"ssid":"' + SSID.encode() + b'","psk":"the new one","x":"another string"}\x00\x07'
(t / "blob").write_text("".join("%08X:  %s\n" % (i, " ".join("%02X" % c for c in raw[i:i+16]) + " ") for i in range(0, len(raw), 16)))
ok(run("find").returncode == 0 and key.read_text() == "the new one", "stored hotspot block")
(t / "blob").unlink(); cfg("typed in it"); (t / "hand").write_text("typed in it\n")
ok(run("find").returncode == 0 and key.read_text() == "typed in it", "typed-in password")
(t / "cfg").write_text(' SSID="a"\n AP_MAC=02:00:00:00:00:01\n PSK=plain words\n'); ok(run("find").returncode == 0, "plain password in the unit's file")
cfg("typed in it"); (t / "hand").unlink(); key.unlink(); (t / "hang").touch(); s = time.time()
ok(run("find").returncode == 1 and time.time() - s < 10, "a silent settings tool does not hold us"); (t / "hang").unlink()
# the watcher follows a change
(t / "pw").write_text("first pass\n"); cfg("first pass")
w = subprocess.Popen([exe, "watch"])
def until(v):
    e = time.time() + 12
    while time.time() < e:
        if key.exists() and key.read_text() == v: return True
        time.sleep(.2)
    return False
try:
    ok(until("first pass"), "watch finds it")
    (t / "pw").write_text("second pass\n"); cfg("second pass", ssid="Other name"); ok(until("second pass"), "watch follows a change")
finally: w.kill(); w.wait()
log = (t / "wlaa_hotspot.log").read_text()
ok(not any(s in log for s in ("first pass", "second pass", "s3cret", "the new one", "typed in it", SSID)), "nothing secret in the log")
print("wlaa_hotspot test:", n, "ok")
