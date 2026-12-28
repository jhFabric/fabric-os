#!/usr/bin/env python3
"""Fabric OS :: write commands.md and ipc.md from the code itself.

  gen-reference.py REPO OUT

commands.md holds the --help text of every fabric-* command, ipc.md the IPC
targets and functions of the shell and its plugins. Generated at build time by
`make install`, so neither page drifts from the code.
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

repo, out = Path(sys.argv[1]).resolve(), Path(sys.argv[2])
FUNCTION = re.compile(r"^\s*function (\w+)\((.*?)\): (\w+)")


def plugin_name(folder: Path) -> str:
    return json.loads((folder / "plugin.json").read_text())["name"]


def usage(command: Path) -> str:
    if command.name == "fabric-hyprctl":     # --help is hyprctl's own
        return "hyprctl with a time limit: fabric-hyprctl ARGUMENTS …"
    env = os.environ | {"FABRIC_SH": str(repo / "share/sh"), "LC_ALL": "C.UTF-8",
                        "PATH": f"{repo / 'bin'}:{os.environ['PATH']}"}
    p = subprocess.run([command, "--help"], env=env, text=True, capture_output=True, timeout=20)
    if p.returncode or not p.stdout.strip():
        sys.exit(f"gen-reference: {command.name} --help: status {p.returncode} {p.stderr.strip()}")
    return p.stdout.strip("\n")


def commands() -> str:
    groups = [("Fabric OS", repo / "bin")]
    groups += [(f"Plugin {plugin_name(d.parent)}", d) for d in sorted((repo / "plugins").glob("*/bin"))]
    index, body = [], []
    for title, folder in groups:
        names = sorted(f for f in folder.iterdir() if f.name.startswith("fabric-") and f.is_file())
        if not names:
            continue
        index.append(f"- {title}: " + ", ".join(f"[`{f.name}`](#{f.name})" for f in names))
        for f in names:
            body += [f"## {f.name}", "", "```text", usage(f), "```", ""]
    return "\n".join(["# Commands", "",
                      "Every `fabric-*` command with its own help text (`--help`). Generated from the",
                      "commands when the package is built.", "", *index, "", *body])


def ipc() -> str:
    lines = ["# IPC", "",
             "What the running shell answers. Call it with a time limit through",
             "`fabric-ipc TARGET FUNCTION [ARGUMENT …]`; `qs -c fabric ipc call` waits without one.",
             "The session rules of the target `lock` are in [session safety](session-safety.md).",
             "Generated from the shell when the package is built.", ""]
    found = {}
    for f in sorted([*(repo / "shell").rglob("*.qml"), *(repo / "plugins").rglob("*.qml")]):
        text = f.read_text()
        for m in re.finditer(r"^( *)IpcHandler \{\n(.*?)^\1\}", text, re.M | re.S):
            target = re.search(r'target: "(\w+)"', m[2])
            if not target:
                sys.exit(f"gen-reference: IpcHandler without a target in {f}")
            plugin = f.relative_to(repo).parts[1] if f.is_relative_to(repo / "plugins") else ""
            calls = [FUNCTION.match(line) for line in m[2].splitlines()]
            found[target[1]] = (plugin, [c for c in calls if c])
    for target, (plugin, calls) in sorted(found.items()):
        lines += [f"## {target}", ""]
        if plugin:
            lines += [f"While the plugin `{plugin}` is on.", ""]
        lines += ["| Function | Arguments | Answer |", "|---|---|---|"]
        lines += [f"| `{c[1]}` | {f'`{c[2]}`' if c[2] else '—'} | {'—' if c[3] == 'void' else c[3]} |" for c in calls]
        lines.append("")
    return "\n".join(lines)


out.mkdir(parents=True, exist_ok=True)
(out / "commands.md").write_text(commands())
(out / "ipc.md").write_text(ipc())
