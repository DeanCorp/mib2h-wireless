#!/usr/bin/env python3
"""tools/exe_check.py must refuse each kind of bad file. Uses a tiny library made here, so it runs without a compiler."""
import importlib.util
import os
import struct
import sys
import tempfile

H = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("exe_check", os.path.join(H, "..", "tools", "exe_check.py"))
x = importlib.util.module_from_spec(spec)
spec.loader.exec_module(x)


def lib(needed="libc.so.3", outside="malloc", export="", machine=40, flags=0x5000002, extra=(), tail=b""):
    strs, at = b"\0", {}
    for s in (needed, outside, export):
        at[s] = len(strs) if s else 0
        strs += s.encode() + b"\0" if s else b""
    syms = b"\0" * 16 + struct.pack("<IIIBBH", at[outside], 0, 0, 0x12, 0, 0)
    if export:
        syms += struct.pack("<IIIBBH", at[export], 4, 4, 0x12, 0, 1)
    hash_ = struct.pack("<III", 1, len(syms) // 16, 0)
    o_str = 52 + 64
    o_sym, o_hash = o_str + len(strs), o_str + len(strs) + len(syms)
    dyn = [(1, at[needed]), (5, o_str), (6, o_sym), (4, o_hash), *extra, (0, 0)]
    d = b"".join(struct.pack("<iI", *e) for e in dyn)
    o_dyn = o_hash + len(hash_)
    size = o_dyn + len(d) + len(tail)
    head = b"\x7fELF\x01\x01\x01" + b"\0" * 9 + struct.pack("<HHIIIIIHHHHHH", 3, machine, 1, 0, 52, 0, flags, 52, 32, 2, 0, 0, 0)
    ph = struct.pack("<8I", 1, 0, 0, 0, size, size, 5, 4) + struct.pack("<8I", 2, o_dyn, o_dyn, 0, len(d), len(d), 4, 4)
    return head + ph + strs + syms + hash_ + d + tail


CASES = [
    ("good", {}, None),
    ("another machine", {"machine": 62}, "not ARM"),
    ("old ABI", {"flags": 0x4000000}, "not ARM"),
    ("unknown library", {"needed": "libstdc++.so.6"}, "not known to be on every unit"),
    ("unknown name", {"outside": "posix_magic"}, "takes posix_magic"),
    ("emutls", {"outside": "__emutls_get_address"}, "uses __emutls"),
    ("export", {"export": "send"}, "exports send"),
    ("search path", {"extra": ((15, 1),)}, "search path"),
    ("text relocations", {"extra": ((22, 0),)}, "text relocations"),
    ("private path", {"tail": b"/Users/someone/x.c\0"}, "build computer"),
]
have, fails = {"malloc"}, 0
with tempfile.TemporaryDirectory() as t:
    p = os.path.join(t, "lib.so")
    for name, kw, want in CASES:
        open(p, "wb").write(lib(**kw))
        got = x.check(p, have)
        if (want is None and got) or (want and not any(want in g for g in got)):
            fails += 1
            print("FAIL: %s: %s" % (name, got))
    open(p, "wb").write(b"#!/bin/sh\n")
    if not x.check(p, have):
        fails += 1
        print("FAIL: a script passes as a program")
print("exe_check test: %d cases, %d failed" % (len(CASES) + 1, fails))
sys.exit(1 if fails else 0)
