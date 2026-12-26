#!/usr/bin/env python3
"""Our changes to chrzanowy's menu part (hmi/, GPL-3.0-or-later), made in a COPY of the project:

    python3 -I menu/change.py <copy of chrzanowy/mhi2-wireless-carplay at a1b9937>

1. Its three places on the unit are in our own folder, so uninstalling ours removes them.
2. With no phone there it looks at its files every 2 seconds, not every half second (CONTRIBUTING.md, rule 13).
3. The firmware values come from menu/trains.json. Each change must fit exactly once, or nothing is written.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = "hmi/src/com/wlcp/hmi/"
CHANGES = [
    (SRC + "AppRuntime.java", 'PERSIST = "/mnt/persist/wlcp"', 'PERSIST = "/mnt/ota/aabt/menu"'),
    (SRC + "WlRuntime.java", '"/mnt/persist/wlcp/HMI_DISABLED"', '"/mnt/ota/aabt/menu/HMI_DISABLED"'),
    (SRC + "WlRuntime.java", '"/mnt/ota/wlcp/logs/hmi.log"', '"/mnt/ota/aabt/menu/hmi.log"'),
    (SRC + "WlRuntime.java", "lock.wait(left);", "lock.wait(lastGood == null ? left + 1500L : left);   // mib2h: 2 s without a phone"),
    ("hmi/build.sh", 'firmware/fw_profile.py" "$FW"', 'firmware/fwval.py" "$FW"'),
]
FWVAL = """import json, os, sys
v = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "trains.json")))[sys.argv[1]]
v = v[sys.argv[2].split(".")[-1]]
print("\\n".join(v) if isinstance(v, list) else v)
"""


def main():
    root = sys.argv[1]
    text = {}
    for f, a, b in CHANGES:
        s = text.setdefault(f, open(os.path.join(root, f)).read())
        if s.count(a) != 1:
            sys.exit("%s: %r is there %d times, not once. Nothing changed." % (f, a, s.count(a)))
        text[f] = s.replace(a, b)
    for f, s in text.items():
        open(os.path.join(root, f), "w").write(s)
    open(os.path.join(root, "firmware/fwval.py"), "w").write(FWVAL)
    open(os.path.join(root, "firmware/trains.json"), "w").write(open(os.path.join(HERE, "trains.json")).read())
    print("changed: %d places" % len(CHANGES))


if __name__ == "__main__":
    main()
