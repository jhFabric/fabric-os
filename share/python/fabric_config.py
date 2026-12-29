"""One JSON boundary for Fabric commands and the shell. Never log file contents."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile

HOME = Path.home()
CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or HOME / ".config") / "fabric"
STATE = Path(os.getenv("XDG_STATE_HOME") or HOME / ".local/state") / "fabric/config"
# One state home may serve several profiles. Never recover one into another.
STATE /= hashlib.sha256(os.fsencode(CONFIG.absolute())).hexdigest()
SYSTEM = Path(os.getenv("FABRIC_PLUGIN_SYSTEM") or "/usr/share/fabric/plugins")
RENAMES = Path(os.getenv("FABRIC_RENAMES") or Path(__file__).resolve().parent.parent / "config/renames.json")
INDEX = Path(os.getenv("FABRIC_PLUGIN_INDEX") or "/usr/share/fabric/plugin-index.json")
OWN = Path(os.getenv("XDG_DATA_HOME") or HOME / ".local/share") / "fabric/plugins"
FRESH = {"plugins": {"disabled": []}, "features": {}, "menu": {"items": []},
         "commands": {"commands": []}, "bar": {}}
INVALID = (OSError, ValueError, RecursionError)
# The keys of a plugin.json (pkg/fabric-plugin/plugin.schema.json); a copy of a
# packaged plugin also says what it was forked from.
KEYS = set("""id name version api tier description fromCore installOnUpdate keybindCommands
    renamedFrom requires hypr systemUnits units roles indicators widgets overlays capture commands
    menu setupMenu setup offer settings media accounts thirdParty package forkedFrom""".split())


def warn(source, message):
    print(f"fabric-config: {source}: {message}", file=sys.stderr)


def require(ok):
    if not ok:
        raise ValueError()


def text(v):
    return isinstance(v, str) and v.strip() and "\0" not in v


def identifier(v):
    return text(v) and re.fullmatch("[a-z0-9][a-z0-9-]{0,39}", v)


def unique(pairs):
    obj = dict(pairs)
    require(len(pairs) == len(obj) and "__proto__" not in obj)
    return obj


def load(path):
    if not path.is_file():
        raise ValueError()
    v = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
    json.dumps(v, allow_nan=False, ensure_ascii=False).encode()
    return v


def strings(item, fields):
    return isinstance(item, dict) and all(text(item.get(k)) for k in fields.split())


def command(item, patch=False):
    return (strings(item, "id" if patch else "id name command")
            and all(isinstance(item[k], str) for k in
                    ("name", "command", "when", "suggest", "argument", "icon") if k in item)
            and isinstance(item.get("hidden", False), bool)
            and isinstance(item.get("aliases", []), list)
            and all(text(a) for a in item.get("aliases", [])))


def menu(node, source=None, depth=0):
    require(depth < 40 and isinstance(node, dict) and isinstance(node.get("items"), list))
    valid = []
    for i, row in enumerate(node["items"]):
        try:
            require(strings(row, "id"))
            for k, v in row.items():
                if k in ("hidden", "stay", "needsSetup", "pluginMenus"):
                    require(isinstance(v, bool))
                elif k == "edit":
                    require(strings(v, "provider action preview"))
                    require(all(isinstance(value, bool if key == "stay" else str)
                                for key, value in v.items()))
                elif k == "open":
                    menu(v, source, depth + 1)
                elif k != "items":
                    require(isinstance(v, str))
            if "items" in row:
                menu(row, source, depth + 1)
            elif source:
                require(strings(row, "label") and (text(row.get("action")) or text(row.get("provider"))))
            valid.append(row)
        except ValueError:
            if not source:
                raise
            warn(source, f"invalid menu row at depth {depth}, index {i}")
    node["items"] = valid


def validate(name, v, settings):
    require(isinstance(v, dict))
    if name == "plugins":
        for ids in (v.get("disabled"), v.get("enabled", [])):
            require(isinstance(ids, list) and all(map(identifier, ids)))
    elif name == "features":
        require(v and all(text(value) and (k not in settings or value in settings[k]["values"])
                          for k, value in v.items()))
    elif name == "commands":
        require(isinstance(v.get("commands"), list) and all(command(c, True) for c in v["commands"]))
    elif name == "menu":
        for key in ("label", "action", "provider", "when", "checked"):
            require(key not in v or isinstance(v[key], str))
        menu(v)
    elif name == "bar":
        require(any(k in v for k in ("left", "center", "right", "indicators", "_doc")))
        require(isinstance(v.get("indicators", {}), dict))
        require(isinstance(v.get("indicators", {}).get("lidAwake", ""), str))
        for section in ("left", "center", "right"):
            entries = v.get(section, [])
            if isinstance(entries, dict):   # changes to the shipped section
                require(entries.keys() <= {"add", "remove", "_doc"})
                require(isinstance(entries.get("remove", []), list) and all(map(text, entries.get("remove", []))))
                entries = entries.get("add", [])
            require(isinstance(entries, list))
            for e in entries:
                require(text(e) or strings(e, "id") or isinstance(e, dict) and e.get("type") == "button")
    return v


def atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    require(not path.is_symlink())
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        try:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
            os.replace(f.name, path)
        finally:
            Path(f.name).unlink(missing_ok=True)


def save(path, v):
    atomic(path, (json.dumps(v, ensure_ascii=False, indent=2, allow_nan=False) + "\n").encode())


def read(name, strict=False, settings=None, audit=False):
    """Missing is fresh only until a file has been observed, even a broken one."""
    path = CONFIG / (name + ".json")
    backup = STATE / path.name
    try:
        try:
            path.lstat()
        except FileNotFoundError:
            if not backup.exists() and not path.is_symlink():
                return FRESH[name].copy()
            raise
        v = validate(name, load(path), settings or {})
        if name == "features" and backup.is_file():
            try:
                previous = load(backup)
            except INVALID:
                previous = None
            if isinstance(previous, dict):
                # The feature editor only sets values. Removing a known key
                # is ambiguous and can silently activate another provider.
                require(previous.keys() <= v.keys())
    except INVALID:
        warn(path.name, "missing or invalid, refusing writes")
        if not audit and not backup.exists():
            save(backup, None)
        if not strict:
            try:
                v = validate(name, load(backup), settings or {})
                warn(path.name, "using last valid configuration")
                return v
            except INVALID:
                warn(path.name, "no valid fallback")
        return None
    if audit:
        return v
    try:
        if load(backup) == v:
            return v
    except INVALID:
        pass
    save(backup, v)
    return v


def unit(v):
    return text(v) and re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9@_.-]*\.(service|timer|socket|path)", v)


def indicator(v):
    return (strings(v, "id icon state") and identifier(v["id"])
            and all(isinstance(v[k], str) for k in ("on", "off", "open", "onTip", "onTipMany", "offTip") if k in v)
            and isinstance(v.get("alert", False), bool) and type(v.get("order", 0)) is int)


def asset(folder, value, suffix):
    return (text(value) and value.endswith(suffix) and not Path(value).is_absolute()
            and ".." not in Path(value).parts and (folder / value).is_file())


def manifest(folder, own):
    p = load(folder / "plugin.json")
    require(strings(p, "id name version") and p["id"] == folder.name and identifier(p["id"]))
    require(type(p.get("api")) is int)
    require(isinstance(p.get("description", ""), str))
    require(isinstance(p.get("thirdParty", []), list)
            and all(strings(dep, "name") for dep in p.get("thirdParty", [])))
    require(isinstance(p.get("requires", []), list) and all(map(identifier, p.get("requires", []))))
    p.update(own=own, dir=str(folder), requires=p.get("requires", []), enabled=True,
             tier="core" if p.get("tier") == "core" else "addon")
    if p["api"] != 1:
        warn(folder.name, "unsupported plugin API")
        p.pop("settings", None)
        return p
    unknown = sorted(p.keys() - KEYS - {"own", "dir", "enabled", "renamedTo", "supersededBy"})
    if unknown:
        warn(folder.name, "unknown key " + ", ".join(repr(k)[:40] for k in unknown))
    for key, valid in (("units", unit), ("indicators", indicator)):
        if key in p:
            if not isinstance(p[key], list):
                warn(folder.name, "invalid " + key)
                p[key] = []
            for i, v in enumerate(p[key]):
                if not valid(v):
                    warn(folder.name, f"invalid {key}[{i}]")
            p[key] = [v for v in p[key] if valid(v)]
    if "roles" in p:
        roles = p["roles"] if isinstance(p["roles"], dict) else {}
        p["roles"] = {k: v for k, v in roles.items() if identifier(k) and strings(v, "command")
                      and all(isinstance(s, str) for s in v.values())}
        if len(roles) != len(p["roles"]) or not roles:
            warn(folder.name, "invalid roles")
    for key in ("widgets", "overlays"):
        parts = p.get(key, {})
        p[key] = {}
        if not isinstance(parts, dict):
            warn(folder.name, "invalid " + key)
            continue
        for k, v in parts.items():
            if asset(folder, v, ".qml"):
                p[key][k] = str(folder / v)
            else:
                warn(folder.name, "invalid or missing " + key + " file")
    if "hypr" in p and not asset(folder, p["hypr"], ".lua"):
        warn(folder.name, "invalid or missing hypr file")
        del p["hypr"]
    for key in ("commands", "capture"):
        if key not in p:
            continue
        items = p[key]
        p[key] = []
        if not isinstance(items, list):
            warn(folder.name, "invalid " + key)
            continue
        for i, c in enumerate(items):
            if command(c):
                p[key].append(c)
            else:
                warn(folder.name, f"invalid {key}[{i}]")
    for key in ("menu", "setupMenu", "setup", "media", "settings"):
        if key not in p:
            continue
        v = p[key]
        try:
            require(isinstance(v, dict))
            if key == "setup":
                require(strings(v, "ready run") and all(isinstance(s, str) for s in v.values()))
            elif key == "media":
                require(strings(v, "command") and isinstance(v.get("services"), list))
                require(all(strings(s, "id name") and isinstance(s.get("identity", ""), str)
                            for s in v["services"]))
            elif key == "settings":
                for k, s in v.items():
                    require(text(k) and isinstance(s, dict) and isinstance(s.get("values"), list)
                            and s["values"] and all(map(text, s["values"]))
                            and s.get("default", s["values"][0]) in s["values"])
            else:
                menu(v, folder.name)
        except ValueError:
            warn(folder.name, "invalid " + key)
            del p[key]
            if key in ("settings", "setup"):
                p["enabled"] = False
    return p


def former_ids(p):
    former = p.get("renamedFrom", [])
    require(isinstance(former, list) and all(map(identifier, former)) and len(set(former)) == len(former))
    return former


def renames():
    """{current id: [former ids]} from the packaged index. Personal manifests are
    never asked. None when the index cannot be trusted."""
    try:
        index = load(INDEX)
        require(isinstance(index, dict) and index and all(map(identifier, index)))
        names, successor = {}, {}
        for k, p in index.items():
            require(isinstance(p, dict))
            names[k] = former_ids(p)
            for old in names[k]:
                # One successor per former id, and never one that is still in use.
                require(old not in index and old not in successor)
                successor[old] = k
        # Nothing in an index shows what it lacks. The installed packages do:
        # it has to explain every rename their own manifests declare.
        for file in SYSTEM.glob("*/plugin.json"):
            try:
                p = load(file)
                require(isinstance(p, dict))
            except INVALID:
                continue   # not loaded as a plugin either
            k = successor.get(file.parent.name, file.parent.name)
            claims = set(former_ids(p))
            if "renamedFrom" not in index.get(k, {}):
                # The packaged rule always writes the field. Without it, a
                # replaced plugin package may be a rename that got lost.
                package = p.get("package")
                replaced = package.get("replaces") if isinstance(package, dict) else None
                require(isinstance(replaced, (list, type(None))))
                claims.update(r.removeprefix("fabric-plugin-") for r in replaced or []
                              if isinstance(r, str) and r.startswith("fabric-plugin-"))
            require(claims <= set(names.get(k, [])))
        return {k: former for k, former in names.items() if former}
    except INVALID:
        warn(INDEX.name, "missing, invalid or incomplete, plugin renames unknown")
        return None


def changed_names(kind):
    """{old: new} of share/renames.json, without the names that are just gone."""
    try:
        names = load(RENAMES)[kind]
        require(isinstance(names, dict))
        return {old: new for old, new in names.items() if text(new)}
    except (*INVALID, KeyError, TypeError):
        warn(RENAMES.name, "missing or invalid, renames unknown")
        return {}


def child(node, name):
    return next((i for i in node.get("items", []) if i["id"] == name), None)


def follow_renames(name, v):
    """The personal menu and commands in today's names. Only in memory: the file
    stays as its owner wrote it."""
    if name == "commands":
        names = changed_names(name)
        ids = {c["id"] for c in v["commands"]}
        for c in v["commands"]:
            if names.get(c["id"], c["id"]) not in ids:
                c["id"] = names[c["id"]]
        return v
    # The deepest first, so "a.b" moves before "a" does.
    for old, new in sorted(changed_names(name).items(), key=lambda kv: -kv[0].count(".")):
        *parents, last = old.split(".")
        above = v
        for part in parents:
            above = above and child(above, part)
        node = above and child(above, last)
        # With a label it is a row of the user's own under a name that is free again.
        if not node or "label" in node:
            continue
        above["items"].remove(node)
        target = v
        for part in new.split("."):
            row = child(target, part)
            if row is None:
                row = {"id": part}
                target.setdefault("items", []).append(row)
            target = row
        for k, value in node.items():
            if k == "items":
                target.setdefault("items", []).extend(
                    i for i in value if child(target, i["id"]) is None)
            elif k != "id":
                target.setdefault(k, value)
    return v


def is_off(plugin, choices, names):
    """A disable outlives a rename until the current id was enabled explicitly."""
    disabled = choices["disabled"]
    return plugin in disabled or (plugin not in choices.get("enabled", [])
                                  and any(old in disabled for old in names.get(plugin, [])))


def owned(plugin):
    folder = OWN / plugin
    return folder.is_dir() or folder.is_symlink()


def stand_in(plugin, choices, names):
    """The personal copy under a former id that replaces this packaged plugin.
    Even a damaged one counts, as it does under an unchanged id. It steps back
    only when it is switched off and the current id was enabled explicitly."""
    if owned(plugin):
        return None
    for old in names.get(plugin, []):
        if owned(old) and not (old in choices["disabled"] and plugin in choices.get("enabled", [])):
            return old
    return None


def choose(choices, names, enable, ids):
    """Record explicit decisions, newest wins. "enabled" only holds a current
    id whose former id stays disabled: the evidence that tells a deliberate
    choice from an old disable."""
    disabled, enabled = set(choices["disabled"]), set(choices.get("enabled", []))
    # A decision about a former id (a personal copy) replaces its successor's.
    enabled -= {k for k, former in names.items() if set(former).intersection(ids)}
    if enable:
        disabled.difference_update(ids)
        enabled.update(k for k in ids if disabled.intersection(names.get(k, [])))
    else:
        disabled.update(ids)
        enabled.difference_update(ids)
    choices["disabled"] = sorted(disabled)
    choices.pop("enabled", None)
    if enabled:
        choices["enabled"] = sorted(enabled)
    for k in ids if enable else ():
        old = stand_in(k, choices, names)
        if old:
            warn(k, f"your own plugin '{old}' is used in its place; disable or remove '{old}' first")
            raise ValueError()


def registry():
    plugins = {}
    for folder in (SYSTEM, OWN):
        if not folder.exists():
            continue
        for d in sorted(folder.iterdir()):
            if not identifier(d.name) or not (d.is_dir() or d.is_symlink()):
                continue
            # A damaged personal fork must never reveal the packaged default.
            packaged = plugins.pop(d.name, None)
            try:
                plugins[d.name] = manifest(d, folder == OWN)
            except INVALID:
                warn(d.name, "invalid or missing plugin.json")
                continue
            # A sound copy made for another plugin API cannot run here.
            if packaged and plugins[d.name]["api"] != 1 and packaged["api"] == 1:
                warn(d.name, "your copy is made for another plugin API, the packaged plugin is used")
                plugins[d.name] = dict(packaged, ownUnused=str(d))
    return plugins


def main(action, name="", *args):
    require(name in FRESH or action == "registry")
    reg = registry() if action == "registry" or name == "features" else {}
    settings = {k: v for p in reg.values() for k, v in p.get("settings", {}).items()}
    if action == "audit":
        require(read(name, strict=True, settings=settings, audit=True) is not None)
        return
    if action == "registry":
        choices = read("plugins")
        features = read("features", settings=settings)
        names = renames()
        known = choices is not None and names is not None
        for k, p in reg.items():
            for key in ("renamedFrom", "renamedTo", "supersededBy"):
                p.pop(key, None)
            p["enabled"] = (known and not is_off(k, choices, names) and p["api"] == 1
                            and p.get("enabled") is not False and (features is not None or not p.get("settings")))
        for k, former in (names or {}).items():
            for old in former:
                if old in reg:
                    reg[old]["renamedTo"] = k
            if k not in reg:
                continue
            reg[k]["renamedFrom"] = former
            old = stand_in(k, choices, names) if known else None
            if old:
                reg[k].update(enabled=False, supersededBy=old)
            for old in former:
                if reg[k]["own"] and reg[k]["enabled"] and reg.get(old, {}).get("enabled"):
                    warn(k, f"your own plugins '{old}' and '{k}' are the same plugin before and after "
                            "its rename and both are on; disable one")
        return reg
    if action == "renames":
        names = renames()
        require(names is not None)
        return names
    v = read(name, strict=action not in ("read", "get"), settings=settings)
    require(v is not None)
    if name in ("menu", "commands"):
        follow_renames(name, v)
    if action in ("strict", "read"):
        return v
    if name == "plugins":
        names = renames()
        require(names is not None)
        if action == "exclusions":
            # What this account keeps off, in the ids of the current catalogue.
            return sorted(set(v["disabled"]).union(k for k in names if is_off(k, v, names)))
    if action == "get" and name == "features":
        key, = args
        require(key in settings)
        option = settings[key]
        return v.get(key, option.get("default", option["values"][0]))
    if name == "plugins":
        require(action in ("enable", "disable") and all(map(identifier, args)))
        choose(v, names, action == "enable", args)
    elif action == "set" and name == "features":
        key, value = args
        require(key in settings and value in settings[key]["values"])
        v[key] = value
    elif name == "commands" and action in ("set", "hide", "remove"):
        key, = args
        current = v["commands"]
        if action == "set":
            patch = json.load(sys.stdin)
            require(command(patch) and patch["id"] == key)
            for item in current:
                if item["id"] == key:
                    item.update(patch)
                    item.pop("hidden", None)
                    break
            else:
                current.append(patch)
        else:
            v["commands"] = [c for c in current if c["id"] != key]
            if action == "hide":
                v["commands"].append({"id": key, "hidden": True})
    else:
        raise ValueError()
    validate(name, v, settings)
    save(CONFIG / (name + ".json"), v)
    save(STATE / (name + ".json"), v)


if __name__ == "__main__":
    try:
        if sys.argv[1:2] == ["audit"]:
            main(*sys.argv[1:])
            sys.exit(0)
        STATE.mkdir(parents=True, mode=0o700, exist_ok=True)
        with (STATE / ".lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            result = main(*sys.argv[1:])
            if result is not None:
                print(result if isinstance(result, str) else json.dumps(result))
    except INVALID:
        warn("configuration", "operation refused")
        sys.exit(1)
