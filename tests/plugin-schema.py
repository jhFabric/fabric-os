"""Every plugin.json against pkg/fabric-plugin/plugin.schema.json, which names
all keys: a mistyped one fails here instead of being ignored by the shell."""
import copy
import glob
import json
import sys

import jsonschema

schema = json.load(open("pkg/fabric-plugin/plugin.schema.json"))
jsonschema.Draft202012Validator.check_schema(schema)
check = jsonschema.Draft202012Validator(schema)
manifests = {f: json.load(open(f)) for f in sorted(glob.glob("plugins/*/plugin.json"))}
assert manifests, "no plugins found"
errors = [f"{f}: {e.json_path}: {e.message[:200]}" for f, m in manifests.items() for e in check.iter_errors(m)]
if errors:
    sys.exit("\n".join(errors))

# The check at run time (fabric-plugin list) warns about any other key.
sys.path.insert(0, "share/python")
import fabric_config  # noqa: E402
assert fabric_config.KEYS == set(schema["properties"]) | {"forkedFrom"}

# The schema itself: what it has to refuse.
good = manifests["plugins/docker/plugin.json"]
for change in (dict(id="Docker"), dict(version="1.0"), dict(api=2), dict(tier="extra"), dict(comands=[]), dict(units=["a b"]),
               dict(roles={"editor": {"command": "x"}}),
               dict(package={"description": "x"}), dict(setup={"ready": "true"}),
               dict(capture=[{"id": "text", "name": "Text"}]), dict(menu={"items": [{"id": "a", "lable": "A"}]})):
    bad = copy.deepcopy(good)
    bad.update(change)
    assert not check.is_valid(bad), f"accepted: {change}"
print(f"plugin schema: {len(manifests)} manifests ok")
