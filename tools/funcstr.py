"""funcstr.py <elf> <addr>... : GOT-relative strings loaded within +/-0x600 of each address (btstack P4521, GOT 0x2c1268)."""
import sys, struct
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))   # armre.py
from armre import Elf
e = Elf(sys.argv[1]); d = e.d; GOT = 0x2c1268
def s_at(va):
    o = e.off(va)
    if o is None: return None
    end = d.find(b"\0", o, o + 200)
    t = d[o:end]
    return t.decode("latin1") if end > o + 3 and all(32 <= c < 127 or c in (9, 10) for c in t) else None
for a in (int(x, 16) for x in sys.argv[2:]):
    seen = []
    for b in range(a - 0x600, a + 0x600, 4):
        w = e.u32(b)
        if w is None or (w & 0x0f7f0000) != 0x051f0000: continue
        k = w & 0xfff; k = k if w & 0x00800000 else -k
        v = e.u32(b + 8 + k)
        if v is None: continue
        t = s_at((GOT + v) & 0xffffffff)
        if t and t not in seen: seen.append(t)
    print(f"== {a:#x}"); [print("   ", t[:100].replace("\n", " ")) for t in seen[:8]]
