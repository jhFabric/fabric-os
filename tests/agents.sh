#!/usr/bin/env bash
# Capture the detached launch without opening a terminal or touching real sessions.
set -eu
export FABRIC_SH="$PWD/share/sh"
export PATH="$PWD/plugins/claude/bin:$PATH"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" PATH="$tmp:$PATH"
cd "$tmp"
mkdir project
cd project
for cmd in claude codex; do ln -s /usr/bin/false "$tmp/$cmd"; done
printf '%s\n' '#!/bin/bash' 'printf "%s\\n" "$@" > "$HOME/args"' > "$tmp/setsid"
chmod +x "$tmp/setsid"
check_launch() {
  local name=$1 cli=${1,,} option=$2
  shift 2
  "fabric-$cli" ${option:+"$option"}
  test -d "$HOME/$name"
  diff -u <(printf '%s\n' "--working-directory=$HOME/$name" "$cli" "$@") <(sed -n '/^--working-directory=/,$p' "$HOME/args")
}
check_launch Claude '' --permission-mode auto
check_launch Claude --agents agents --permission-mode auto
check_launch Claude --continue --permission-mode auto --continue
check_launch Codex ''
check_launch Codex --resume resume
check_launch Codex --continue resume --last
if fabric-codex --resume extra 2>/dev/null; then exit 1; fi
echo "agents: ok"
