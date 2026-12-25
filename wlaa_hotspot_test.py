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
b:1062713629:2) if [ -n "$2" ]; then echo w >> {t}/writes; if [ -f {t}/garble ]; then rm {t}/garble; echo "00000000:  41 " > {t}/blob; else python3 -I {t}/dump.py "$2" > {t}/blob; fi; else cat {t}/blob 2>/dev/null; fi ;;
esac
exit 0
"""); (t / "pc").chmod(0o755)
(t / "dump.py").write_text("import sys\nr = bytes.fromhex(sys.argv[1])\nfor i in range(0, len(r), 16): print('%08X:  ' % i + ''.join('%02X ' % c for c in r[i:i+16]))\n")
exe = t / "hs"
subprocess.run(["cc", "-Wall", "-Wextra", "-Werror", "-o", exe, here / "wlaa_hotspot.c", f'-DWLAA_DIR="{t}"', f'-DPC="{t}/pc"',
                f'-DAP_CFG="{t}/cfg"', f'-DAP_KEY="{t}/key"', f'-DHAND_PASSWORD="{t}/hand"', f'-DPAGE="{t}/page.sh"', "-DPC_WAIT=3"], check=True)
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
# a new name and password in the stored hotspot
import json
A, B2 = "Golf \\ of \"C\"", 'old "pass" 1\\'
def blob(d, wrap=False):
    r = d if isinstance(d, bytes) else json.dumps(d).encode()
    if wrap: r = b"\0" + len(r).to_bytes(2, "big") + r
    (t / "blob").write_text(subprocess.run([sys.executable, "-I", t / "dump.py", r.hex()], capture_output=True, text=True).stdout)
def stored():
    r = b"".join(bytes.fromhex(l.split(":")[1]) for l in (t / "blob").read_text().splitlines())
    if r[0] == 0: assert int.from_bytes(r[1:3], "big") == len(r) - 3; r = r[3:]
    return json.loads(r)
def do(m, f="before"): return subprocess.run([exe, m, t / f], capture_output=True, text=True)
def doc(ssid=A, pw=B2, num=1): return {"WLANActive": True, "WLANAP": {"Identifier": 1, "Name": "x", "Key0": "other key", f"Key{num}": pw, "KeyNumber": num,
    "SSIDBroadcast": True, "SSID": ssid, "CryptoModel": 7, "Channel": 11, "Active": True}, "WLANClient": [{"SSID": "home } net", "Key0": "their \\\" key"}], "n": -1.5e3, "z": None}
def cfg2(pw, ssid):       # as the unit writes it: no escapes
    cfg(pw, ssid=ssid)
writes = lambda: (t / "writes").read_text().count("w") if (t / "writes").exists() else 0
for wrap in (False, True):
    for f in ("before",): (t / f).unlink(missing_ok=True)
    cfg2(B2, A); blob(doc(), wrap); r = do("new"); d = stored(); w = doc()
    nn, np = d["WLANAP"]["SSID"], d["WLANAP"]["Key1"]
    ok(r.returncode == 0 and nn != A and len(nn) == 8 and nn.startswith("MIB-") and len(np) == 12, "new hotspot")
    w["WLANAP"]["SSID"], w["WLANAP"]["Key1"] = nn, np; ok(d == w, "everything else is as it was")
    ok(nn not in r.stdout and np not in r.stdout, "the new ones are not printed")
    ok((t / "before").read_text() == A + "\n" + B2 + "\n" and (t / "before").stat().st_mode & 0o777 == 0o600, "old ones kept")
    k = writes(); r = do("new"); ok(r.returncode == 1 and writes() == k and stored() == d, "not twice before a restart")
    cfg2(np, nn); r = do("new"); ok(r.returncode == 0 and (t / "before").read_text().startswith(A), "the first old ones stay")
    d = stored(); cfg2(d["WLANAP"]["Key1"], d["WLANAP"]["SSID"]); r = do("old"); ok(r.returncode == 0 and stored() == doc(), "old ones back")
k = writes()
ok(do("old", "none").returncode == 1, "nothing to put back")
for what, b in (("none stored", {"WLANActive": True}), ("another name", doc(ssid="x")), ("another password", doc(pw="not this one")), ("two names", json.dumps(doc()).replace('"Channel"', '"SSID"').encode()),
                ("cut off", json.dumps(doc()).encode()[:-9]), ("not JSON", b"\x01\x02\x03\x04\x05"), ("a wrong length", b"\0\0\x09" + json.dumps(doc()).encode()), ("odd key number", doc() | {"WLANAP": doc()["WLANAP"] | {"KeyNumber": 12}})):
    cfg2(B2, A); blob(b); was = (t / "blob").read_text(); ok(do("new").returncode == 1 and (t / "blob").read_text() == was and writes() == k, "refused: " + what)
(t / "blob").unlink(); ok(do("new").returncode == 1 and writes() == k, "no answer")
blob(doc()); (t / "cfg").unlink(); ok(do("new").returncode == 1 and writes() == k, "hotspot not running")
cfg2(B2, A); (t / "before").unlink(); ok(do("new", "no/such/folder").returncode == 1 and writes() == k and stored() == doc(), "no backup, no change")
(t / "garble").touch(); r = do("new"); ok(r.returncode == 1 and "did not take" in r.stdout and stored() == doc(), "a bad write is put back")
# off and state
(t / "sw").write_text("1\n"); ok(run("state").stdout == "on\n" and run("off").returncode == 0 and (t / "sw").read_text() == "0\n" and run("state").stdout == "off\n", "off")
(t / "blob").unlink()
(t / "page.sh").write_text(f"echo x >> {t}/paged\n")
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
    time.sleep(.5); ok((t / "paged").read_text() == "x\nx\n", "the page's values follow")
finally: w.kill(); w.wait()
log = (t / "wlaa_hotspot.log").read_text()
ok(not any(s in log for s in ("first pass", "second pass", "s3cret", "the new one", "typed in it", SSID, A, B2, "MIB-")), "nothing secret in the log")
print("wlaa_hotspot test:", n, "ok")
