#!/usr/bin/env python3
"""Find the six btstack functions we call in another train's btstack.

    python3 -I btstack_find.py KNOWN OTHER...

KNOWN is the P4521 btstack (its addresses are in ../btstacks.h). Every build is
the same Blue SDK source, so a function keeps its shape: its instructions are
compared with the parts that move between builds (branch distances, table
offsets) left out. An address counts only when exactly one place matches.
Prints a btstacks.h entry per file, or what is missing. Reads files only.
"""
import re, struct, sys, os

NAMES = ["F_SDP_ADD", "F_RF_REGISTER", "F_RF_ACCEPT", "F_RF_SEND", "F_RF_CREDIT", "F_RF_FRAMESIZE"]
BASE = 0x100000
# RF_FrameSize and RF_SendData as btstack 1830768 (K2570) has them, read 2026-12-27. The same steps with the same fields of the
# channel (+0x5c, 0x5d, 0x5e, 0x64) and of the packet (+8, 0xc, 0x14); only the row size of btstack's own table differs (0x2050, not 0xaf8).
OLDER = {"F_RF_FRAMESIZE": 0x275678, "F_RF_SEND": 0x275800}


def known_addresses():
    h = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "btstacks.h")).read()
    return {n: int(re.search(r"\[%s\]\s*=\s*\{ (0x[0-9a-f]+)" % n, h).group(1), 16) for n in NAMES}


def load(path):
    d = open(path, "rb").read()
    if d[:4] != b"\x7fELF":
        raise SystemExit(path + ": not an ELF file")
    entry, phoff = struct.unpack_from("<II", d, 24)
    n = struct.unpack_from("<H", d, 44)[0]
    for i in range(n):
        t, off, va, _pa, fsz, _msz, fl, _al = struct.unpack_from("<8I", d, phoff + 32 * i)
        if t == 1 and fl & 1:
            fsz &= ~3
            return entry, va, struct.unpack_from("<%dI" % (fsz // 4), d, off)
    raise SystemExit(path + ": no code")


def shape(w):
    """An instruction without the parts that move between builds."""
    if (w >> 25) & 7 == 5:                       # b / bl
        return w & 0xff000000
    if (w & 0x0f7f0000) == 0x051f0000:           # ldr rX, [pc, #n]
        return w & 0xfffff000
    if (w & 0x0ff00000) in (0x03000000, 0x03400000):  # movw / movt
        return w & 0xfff0f000
    return w


def length(words, i):
    """To the first return no earlier branch jumps past, at most 60 instructions."""
    far = i
    for k in range(i, min(i + 60, len(words))):
        w = words[k]
        if (w >> 24) & 0xf == 0xa:                # b (not bl)
            d = w & 0xffffff
            t = k + 2 + (d - 0x1000000 if d & 0x800000 else d)
            if i < t < i + 200:
                far = max(far, t)
        if k >= far and ((w & 0xffff8000) == 0xe8bd8000 or w == 0xe12fff1e or w >> 24 == 0xea):
            return k - i + 1
    return 60


def in_place(hit):
    """The RFCOMM ones come from one source file: same order, close together."""
    a = [hit[n][0] for n in ("F_RF_FRAMESIZE", "F_RF_CREDIT", "F_RF_SEND", "F_RF_ACCEPT", "F_RF_REGISTER")]
    return a == sorted(a) and (a[4] - a[0]) * 4 < 0x1000


def find(sig, shapes, index):
    return [i for i in index.get(sig[0], ()) if shapes[i:i + len(sig)] == sig]


def signatures(path, addresses=None):
    _, va, words = load(path)
    sh = [shape(w) for w in words]
    out = {}
    for n, a in (addresses or known_addresses()).items():
        i = (a - va) // 4
        out[n] = sh[i:i + length(words, i)]
    return out


def solve(path, sigs):
    entry, va, words = load(path)
    sh = [shape(w) for w in words]
    index = {}
    first = {s[0] for s in sigs.values()}
    for i, x in enumerate(sh):
        if x in first:
            index.setdefault(x, []).append(i)
    hit = {n: find(s, sh, index) for n, s in sigs.items()}
    return entry, va, words, hit


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    sigs = signatures(sys.argv[1])
    print("instructions compared: " + ", ".join("%s %d" % (n[2:], len(s)) for n, s in sigs.items()), file=sys.stderr)
    bad = 0
    for p in sys.argv[2:]:
        entry, va, words, hit = solve(p, sigs)
        miss = ["%s %d places" % (n, len(h)) for n, h in hit.items() if len(h) != 1]
        if not miss and not in_place(hit):
            miss = ["found, but not beside each other"]
        if miss or va != BASE:
            bad += 1
            print("/* %s %d: not solved: %s%s */" % (os.path.basename(p), os.path.getsize(p), ", ".join(miss),
                                                      "" if va == BASE else " loaded at %#x" % va))
            continue
        print('    { "%s %d", %#x, {' % (os.path.basename(p), os.path.getsize(p), entry))
        for n in NAMES:
            i = hit[n][0]
            print("        [%s] = { %#x, { %s } }," % (n, va + 4 * i, ", ".join("0x%08x" % w for w in words[i:i + 4])))
        print("    } },")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
