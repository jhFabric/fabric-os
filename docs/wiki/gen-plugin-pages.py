#!/usr/bin/env python3
"""Fabric OS :: write the wiki's plugin pages from the plugins themselves.

  gen-plugin-pages.py REPO OUT

REPO is the fabric-os checkout, OUT the wiki's Fabric-Plugins folder. For
every plugins/<id>/plugin.json it writes Core/<Name>.md or Add-Ons/<Name>.md:
what the plugin adds (bar widgets, menu rows, launcher commands, keys,
settings), what it needs (its package depends, other plugins) and the
third-party software it wraps (all from plugin.json), then the plugin's own README.md as "How it
works". Third-Party/<Name>.md gets one page per wrapped program with the
plugins that use it. Generated at build time, so the pages never drift from
the code. Run by `make install`.
"""
import json
import re
import sys
from pathlib import Path

repo, out = Path(sys.argv[1]), Path(sys.argv[2])
menu = json.loads((repo / "share/config/menu.json").read_text())


def labels(items: list, prefix: tuple = ()) -> dict:
    """Menu path of ids -> its labels, from the core menu."""
    found = {}
    for it in items:
        path = prefix + (it.get("id"),)
        found[path] = it.get("label", it.get("id"))
        found.update(labels(it.get("items", []), path))
    return found


CORE_LABELS = labels(menu["items"])


def menu_rows(items: list, prefix: tuple = ()) -> list[tuple[str, str]]:
    """The rows a plugin adds: (path with labels, description)."""
    rows = []
    for it in items:
        path = prefix + (it.get("id"),)
        if it.get("items"):
            rows += menu_rows(it["items"], path)
        elif path not in CORE_LABELS or "action" in it or "provider" in it:
            names = [CORE_LABELS.get(path[:i + 1], it.get("label", path[i])) for i in range(len(path) - 1)]
            names.append(it.get("label", path[-1]))
            rows.append((" › ".join(names), it.get("description", "")))
    return rows


def package_depends(p: dict) -> tuple[list[str], list[str]]:
    """The package's depends and optdepends ("package" in plugin.json)."""
    pkg = p.get("package", {})
    return [d for d in pkg.get("depends", []) if d != "fabric-os"], list(pkg.get("optdepends", []))


def keys(pdir: Path, hypr: str) -> list[tuple[str, str]]:
    if not hypr or not (pdir / hypr).is_file():
        return []
    rows = []
    for line in (pdir / hypr).read_text().splitlines():
        if line.lstrip().startswith("--"):
            continue
        m = re.match(r'\s*hl\.bind\((.+?),\s*hl\..*description\s*=\s*"([^"]+)"', line)
        if m:
            key = m.group(1).replace('fabric.mainMod .. "', 'META').replace('"', "").replace(" .. ", "")
            rows.append((key.strip(), m.group(2)))
    return rows


def page_name(name: str) -> str:
    return re.sub(r"[^A-Za-z0-9.+-]+", "-", name).strip("-")


plugins = sorted((json.loads(f.read_text()) | {"_dir": f.parent} for f in (repo / "plugins").glob("*/plugin.json")),
                 key=lambda x: x["id"])
third: dict[str, dict] = {}
for folder in ("Core", "Add-Ons", "Third-Party"):
    (out / folder).mkdir(parents=True, exist_ok=True)

for p in plugins:
    pid, name, pdir = p["id"], p.get("name", p["id"]), p["_dir"]
    tier = "core plugin" if p.get("tier") == "core" else "add-on"
    deps, opts = package_depends(p)
    lines = [f"# {name}", "", p.get("description", ""), "",
             "| | |", "|---|---|",
             f"| Plugin id | `{pid}` |",
             f"| Tier | {tier} ({'installed by default, removable' if tier == 'core plugin' else 'not installed by default'}) |",
             f"| Package | `fabric-plugin-{pid}` |"]
    if p.get("requires"):
        lines.append("| Requires plugins | " + ", ".join(f"`{r}`" for r in p["requires"]) + " |")
    if deps:
        lines.append("| Needs packages | " + ", ".join(f"`{d}`" for d in deps) + " |")
    if opts:
        lines.append("| Optional | " + "; ".join(opts) + " |")
    if p.get("fromCore"):
        lines.append("| History | was part of the core before; existing systems got it as a plugin |")
    lines.append("")

    adds = []
    for wname in (p.get("widgets") or {}):
        ref = pid if wname == pid else f"{pid}.{wname}"
        adds.append(f"- Bar widget `{ref}` (add it to `~/.config/fabric/bar.json`).")
    for path, desc in menu_rows((p.get("menu") or {}).get("items", [])):
        adds.append(f"- Menu › {path}" + (f" — {desc}" if desc else ""))
    for c in p.get("commands") or []:
        al = ", ".join(c.get("aliases") or [])
        adds.append(f"- Launcher command *{c.get('name', c.get('id'))}*" + (f" (also: {al})" if al else "") + f": `{c.get('command', '')}`")
    for key, desc in keys(pdir, p.get("hypr", "")):
        adds.append(f"- Key {key}: {desc}")
    for key, spec in (p.get("settings") or {}).items():
        vals = " | ".join(str(v.get("value", v)) if isinstance(v, dict) else str(v) for v in spec.get("values", []))
        adds.append(f"- Setting `{key}` (Menu › Setup › Plugins › this plugin): {vals}; default `{spec.get('default')}`")
    for i in p.get("indicators") or []:
        adds.append(f"- Bar indicator: {i.get('onTip', i['id'])}")
    for role, spec in (p.get("roles") or {}).items():
        adds.append(f"- Fills the role `{role}`: `{spec['command']}`")
    for u in p.get("units") or []:
        adds.append(f"- The user unit `{u}` runs only while the plugin is on.")
    for u in p.get("systemUnits") or []:
        adds.append(f"- Enables the system unit `{u}` when installed through `fabric-plugin install`.")
    if adds:
        lines += ["## What it adds", ""] + adds + [""]

    tps = p.get("thirdParty") or []
    if tps:
        lines += ["## Third party", ""]
        for t in tps:
            fname = page_name(t["name"])
            lines.append(f"- [{t['name']}](../Third-Party/{fname}.md)")
            entry = third.setdefault(fname, {"name": t["name"], "package": t.get("package", ""),
                                             "url": t.get("url", ""), "used": []})
            entry["used"].append((name, pid, "Core" if tier == "core plugin" else "Add-Ons"))
        lines.append("")

    readme = pdir / "README.md"
    lines += ["## How it works", ""]
    if readme.is_file():
        text = readme.read_text().strip()
        text = re.sub(r"\A# .*\n+", "", text)       # its own title is this page's
        lines.append(text)
    else:
        lines.append("Not described yet. The plugin's files are in "
                     f"`/usr/share/fabric/plugins/{pid}/`.")
    lines += ["", "## Manage it", "",
              f"Menu › Setup › Plugins, or `fabric-plugin toggle {pid}`, `fabric-plugin remove {pid}`, "
              f"`fabric-plugin fork {pid}` (your own copy in `~/.local/share/fabric/plugins/{pid}`).", ""]
    folder = "Core" if tier == "core plugin" else "Add-Ons"
    (out / folder / f"{page_name(name)}.md").write_text("\n".join(lines))

for fname, t in sorted(third.items()):
    users = " and ".join(n for n, _, _ in t["used"])
    lines = [f"# {t['name']}", "",
             f"Outside software that the {users} plugin{'s' if len(t['used']) > 1 else ''} "
             "brings. Fabric OS does not develop it; it is installed and removed with "
             f"{'those plugins' if len(t['used']) > 1 else 'the plugin'}.", "", "| | |", "|---|---|"]
    if t["package"]:
        lines.append(f"| Package | {t['package']} |")
    if t["url"]:
        lines.append(f"| Project | <{t['url']}> |")
    lines += ["", "## Used by", ""]
    for name, pid, folder in t["used"]:
        lines.append(f"- [{name}](../{folder}/{page_name(name)}.md) (`{pid}`)")
    lines.append("")
    (out / "Third-Party" / f"{fname}.md").write_text("\n".join(lines))

index = ["# Fabric plugins", "",
         "Every plugin Fabric OS ships, generated from the plugins themselves. "
         "*Core plugins* are installed by default and may be removed; *add-ons* "
         "are installed by choice; *third party* is the outside software a plugin wraps "
         "(ADR 0010).", ""]
for folder, title in (("Core", "Core plugins"), ("Add-Ons", "Add-ons"), ("Third-Party", "Third party")):
    index += [f"## {title}", ""]
    for f in sorted((out / folder).glob("*.md")):
        index.append(f"- [{f.stem.replace('-', ' ')}]({folder}/{f.name})")
    index.append("")
(out / "README.md").write_text("\n".join(index))
