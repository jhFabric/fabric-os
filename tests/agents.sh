#!/usr/bin/env bash
# Capture the detached launch without opening a terminal or touching real sessions.
set -eu
export FABRIC_SH="$PWD/share/sh"
export PATH="$PWD/plugins/agents/bin:$PATH"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" PATH="$tmp:$PATH"
cd "$tmp"
mkdir project
cd project
for cmd in claude codex vibe; do ln -s /usr/bin/false "$tmp/$cmd"; done
printf '%s\n' '#!/bin/bash' 'printf "%s\\n" "$@" > "$HOME/args"' > "$tmp/setsid"
chmod +x "$tmp/setsid"
check_launch() {
  local cli=$1 dir=$2 option=$3
  shift 3
  "fabric-$cli" ${option:+"$option"}
  test -d "$HOME/$dir"
  diff -u <(printf '%s\n' "--working-directory=$HOME/$dir" "$cli" "$@") <(sed -n '/^--working-directory=/,$p' "$HOME/args")
}
check_launch claude Agents/Claude '' --permission-mode auto
check_launch claude Agents/Claude --agents agents --permission-mode auto
check_launch claude Agents/Claude --continue --permission-mode auto --continue
check_launch codex Agents/Codex ''
check_launch codex Agents/Codex --resume resume
check_launch codex Agents/Codex --continue resume --last
check_launch vibe Agents/Mistral ''
check_launch vibe Agents/Mistral --resume --resume
check_launch vibe Agents/Mistral --continue --continue
if fabric-codex --resume extra 2>/dev/null; then exit 1; fi
if fabric-vibe --resume extra 2>/dev/null; then exit 1; fi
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
