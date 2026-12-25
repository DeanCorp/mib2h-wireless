"""strrefs.py <elf> <substring>... : where code loads each string, its function, and the calls in it (ARM mode)."""
import sys, struct, collections
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))   # armre.py
from armre import Elf
from capstone import Cs, CS_ARCH_ARM, CS_MODE_ARM
e = Elf(sys.argv[1]); d = e.d
GOT = int(__import__('os').environ.get('GOT', '0x2c1268'), 16)   # btstack P4521: .got
text = [s for s in e.secs if s[1] == 1 and s[2] & 4]
def va_of(off):
    for s in e.secs:
        if s[3] and s[1] == 1 and s[4] <= off < s[4] + s[5]: return s[3] + off - s[4]
# literal pool index: value -> addresses of the words holding it
pool = collections.defaultdict(list)
for s in text:
    for i in range(0, s[5] - 3, 4):
        pool[struct.unpack_from("<I", d, s[4] + i)[0]].append(s[3] + i)
# ldr rX,[pc,#k] index: target word -> instruction addresses
ldrs = collections.defaultdict(list)
for s in text:
    for i in range(0, s[5] - 3, 4):
        w, = struct.unpack_from("<I", d, s[4] + i)
        if (w & 0x0f7f0000) == 0x051f0000:   # ldr Rd,[pc,#+/-imm]
            k = w & 0xfff; k = k if w & 0x00800000 else -k
            ldrs[s[3] + i + 8 + k].append(s[3] + i)
# movw Rd,#lo ... movt Rd,#hi (ARM): full value -> address of the movt
for s_ in text:
    last = {}
    for i in range(0, s_[5] - 3, 4):
        w, = struct.unpack_from("<I", d, s_[4] + i); a = s_[3] + i
        if (w & 0x0ff00000) == 0x03000000:
            last[(w >> 12) & 15] = (a, ((w >> 4) & 0xf000) | (w & 0xfff))
        elif (w & 0x0ff00000) == 0x03400000:
            r = (w >> 12) & 15
            if r in last and a - last[r][0] <= 64:
                v = (((w >> 4) & 0xf000) | (w & 0xfff)) << 16 | last[r][1]
                ldrs[("mv", v)].append(a)
# PIC: ldr Ry,[pc,#k] ... add Rx,pc,Ry  -> value = addaddr + 8 + word
for s_ in text:
    recent = {}
    for i in range(0, s_[5] - 3, 4):
        w, = struct.unpack_from("<I", d, s_[4] + i); a = s_[3] + i
        if (w & 0x0f7f0000) == 0x051f0000:
            k = w & 0xfff; k = k if w & 0x00800000 else -k
            recent[(w >> 12) & 15] = (a, e.u32(a + 8 + k))
        elif (w & 0x0fff0ff0) == 0x008f0000:      # add Rd, pc, Rm
            r = w & 15
            if r in recent and recent[r][1] is not None and a - recent[r][0] <= 96:
                ldrs[("mv", (a + 8 + recent[r][1]) & 0xffffffff)].append(a)
def func_start(a):
    for b in range(a, a - 0x4000, -4):
        w = e.u32(b)
        if w is None: return None
        if (w & 0xffff4000) == 0xe92d4000: return b   # push {...,lr}
    return None
def calls(f):
    md = Cs(CS_ARCH_ARM, CS_MODE_ARM); out = []
    for i in md.disasm(d[e.off(f):e.off(f) + 0x1200], f):
        if i.mnemonic in ("bl", "blx") and "#" in i.op_str:
            out.append((i.address, int(i.op_str.split("#")[1], 0)))
        if i.address > f and i.mnemonic == "push": break
    return out
bases = []
for k, v in ldrs.items():
    val = k[1] if isinstance(k, tuple) else e.u32(k)
    if val is not None: bases.append((val, v))
for pat in sys.argv[2:]:
    b = pat.encode(); o = d.find(b)
    while o != -1:
        st = d.rfind(b"\0", 0, o) + 1; va = va_of(st)
        print(f"=== {pat!r}: string @ {va:#x}: {d[st:d.index(b'\0', st)][:90]!r}")
        hits = [x for pw in pool.get(va, []) for x in ldrs.get(pw, [])] + ldrs.get(("mv", va), [])
        hits += [x for pw in pool.get((va - GOT) & 0xffffffff, []) for x in ldrs.get(pw, [])]   # GOT-relative (PIC)
        # section anchors: base loaded, then add Rx,Rbase,#(va-base) within 12 instructions
        md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
        for base, sites in bases:
            if 0 < va - base < 0x2000:
                for a in sites:
                    for ins in md.disasm(d[e.off(a):e.off(a) + 48], a):
                        if ins.mnemonic in ("add", "sub") and "#" in ins.op_str:
                            k = int(ins.op_str.split("#")[1], 0)
                            if (ins.mnemonic == "add" and k == va - base): hits.append(ins.address)
        for ia in hits:
            if True:
                f = func_start(ia); print(f"  loaded at {ia:#x}, function {f:#x}" if f else f"  loaded at {ia:#x}")
                if f:
                    c = collections.Counter(t for _, t in calls(f))
                    print("    calls:", " ".join(f"{t:#x}{('('+e.name(t)+')') if e.name(t) else ''}x{n}" for t, n in c.most_common(14)))
        o = d.find(b, o + 1)
