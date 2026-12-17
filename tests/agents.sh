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
echo "agent launchers: ok"

# Exercise the protocol offline, including an unsolicited notification.
cat > "$tmp/mock-server" <<'PY'
#!/usr/bin/env python3
import json
import sys
def receive(method):
    request = json.loads(sys.stdin.readline())
    assert request["method"] == method
    return request.get("id")

print(json.dumps({"id": receive("initialize"), "result": {}}), flush=True)
receive("initialized")
request = receive("account/rateLimits/read")
print(json.dumps({"method": "notice"}))
limits = {"primary": {"usedPercent": 0, "windowDurationMins": 300},
          "secondary": {"usedPercent": 75, "windowDurationMins": 10080, "resetsAt": 3600}}
print(json.dumps({"id": request, "result": {"rateLimits": limits}}), flush=True)
PY
chmod +x "$tmp/mock-server"
mv -T "$tmp/mock-server" "$tmp/codex"
fabric-codex-usage | jq -e '.problem == "" and [.limits[].label] == ["5h","7d"] and
  [.limits[].percent] == [0,0.75] and .limits[1].resetsAt == "1970-01-01T01:00:00+00:00"' >/dev/null
printf '#!/bin/sh\nexit 1\n' > "$tmp/codex"
fabric-codex-usage | jq -e '.problem != "" and .limits == []' >/dev/null
echo "codex limits: ok"
