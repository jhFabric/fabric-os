#!/usr/bin/python3
"""Names that personal files refer to (menu rows, commands, descriptions of key
bindings) may not vanish without an entry in share/config/renames.json.

tests/names.json holds every name that was ever shipped; `tests/names.py
--update` adds new ones."""
import glob
import json
from pathlib import Path
import re
import sys

FILE = Path("tests/names.json")
renames = json.load(open("share/config/renames.json"))
manifests = [json.load(open(f)) for f in sorted(glob.glob("plugins/*/plugin.json"))]


def paths(node, above=()):
    for row in node.get("items", []):
        here = (*above, row["id"])
        yield ".".join(here)
        yield from paths(row, here)


lua = "".join(open(f).read() for f in ["share/hypr/hyprland.lua", *sorted(glob.glob("plugins/*/hypr.lua"))])
menus = [json.load(open("share/config/menu.json")), *(m["menu"] for m in manifests if "menu" in m)]
core = json.load(open("share/config/commands.json"))["commands"]
now = {"bindings": set(re.findall(r'description = "([^"]+)"', lua)) | set(re.findall(r'with\([^"]*"([^"]+)"\)', lua)),
       "menu": {p for m in menus for p in paths(m)} | {m["setup"]["menu"] + ".install" for m in manifests if "offer" in m},
       "commands": {c["id"] for c in core} | {c["id"] for m in manifests for c in m.get("commands", [])}}
assert all(len(v) > 20 for v in now.values()), {k: len(v) for k, v in now.items()}

# The plugins' settings: rows that exist at run time only, so nothing to record.
settings = {f"setup.plugins.{tier}.{m['id']}" for m in manifests for tier in ("core", "extra")}

known = {k: set(v) for k, v in json.loads(FILE.read_text()).items()} if FILE.exists() else {k: set() for k in now}
for kind, names in now.items():
    moved = renames[kind]
    # A row below a renamed one moves along.
    covered = lambda n: n in moved or kind == "menu" and any(n.startswith(old + ".") for old in moved)
    gone = sorted(n for n in known[kind] - names if not covered(n))
    assert not gone, f"{kind} gone without an entry in share/config/renames.json: {gone}"
    for old, new in moved.items():
        assert old not in names, f"{kind}: {old} is renamed and still there"
        assert new is None or new in names | settings, f"{kind}: {old} is renamed to {new}, which is not there"
if "--update" in sys.argv:
    FILE.write_text(json.dumps({k: sorted(known[k] | now[k]) for k in now}, ensure_ascii=False, indent=1) + "\n")
else:
    new = {k: sorted(now[k] - known[k]) for k in now if now[k] - known[k]}
    assert not new, f"new names, run tests/names.py --update: {new}"

qml = Path("shell/menu/Menu.qml").read_text()
table = qml[qml.index("readonly property var renamed: ({"):]
table = dict(re.findall(r'"([^"]+)": "([^"]+)"', table[:table.index("})")]))
assert table == {k: v for k, v in renames["menu"].items() if v}, "Menu.qml and share/config/renames.json differ"
print("shipped names: ok, " + ", ".join(f"{len(v)} {k}" for k, v in now.items()))
