#!/usr/bin/env bash
# Exercise real planning and journal updates against an isolated package database.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_STATE_HOME=$tmp/state XDG_CONFIG_HOME=$tmp/config XDG_DATA_HOME=$tmp/data
export FABRIC_PLUGIN_SYSTEM=$tmp/system FABRIC_PLUGIN_INDEX=$tmp/index.json
export FABRIC_DELIVERY=$tmp/fabric-delivery
mkdir -p "$tmp/state/fabric" "$tmp/config/fabric" "$tmp/packages"
# Stub even absolute paths. Never invoke the installed root helper.
cat >"$tmp/pacman" <<'STUB'
#!/usr/bin/env bash
set -eu
case $1 in
  -Qq) find "$HOME/packages" -type f -printf '%f\n' ;;
  -Q) [[ -f $HOME/packages/$2 ]] ;;
  -Rns)
    shift
    printf '%s\n' "$@" | "$FABRIC_DELIVERY" remove
    for pkg in "$@"; do rm "$HOME/packages/$pkg"; done ;;
  -Swdd)
    [[ $2 == --noconfirm ]]
    shift 2
    echo "$*" >>"$HOME/downloads"
    [[ ! -f $HOME/offline ]] ;;
  -S)
    [[ $2 == --needed && $3 == --noconfirm ]]
    shift 3
    echo "$*" >>"$HOME/calls"
    [[ ! -f $HOME/fail ]] || exit 1
    for pkg in "$@"; do touch "$HOME/packages/${pkg#fabric/}"; done ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$tmp/pacman"
# Prevent any fallback to a real privilege or compositor command.
ln -s /usr/bin/false "$tmp/sudo"
printf '%s\n' '#!/bin/sh' 'test "$1" = reload' >"$tmp/hyprctl"
chmod +x "$tmp/hyprctl"
export HYPRLAND_INSTANCE_SIGNATURE=fixture
export PATH=$tmp:$PATH
sudo() {
  case $1 in
    /usr/lib/fabric/fabric-delivery) shift; "$FABRIC_DELIVERY" "$@" ;;
    pacman) shift; "$HOME/pacman" "$@" ;;
    *) return 2 ;;
  esac
}
export -f sudo
adopt_plugins() { bash bin/fabric-plugin adopt "$@"; }
other() {
  XDG_CONFIG_HOME=$tmp/other/config XDG_DATA_HOME=$tmp/other/data XDG_STATE_HOME=$tmp/other/state \
    bash bin/fabric-plugin "$@"
}
echo old >"$tmp/state/fabric/plugins-known"
echo old >"$tmp/state/fabric/plugins-delivered"
echo '{"old":{"tier":"core","installOnUpdate":true},"plain":{},"optional":{},"removed-addon":{}}' >"$FABRIC_PLUGIN_INDEX"
sed -e "s|/var/lib/fabric|$tmp/machine|g" -e "s|/usr/bin/pacman|$tmp/pacman|g" \
    -e "s|/usr/share/fabric/plugin-index.json|$tmp/index.json|g" \
    -e "s|OWNER = 0|OWNER = $UID|" libexec/fabric-delivery >"$FABRIC_DELIVERY"
chmod +x "$FABRIC_DELIVERY"
if other adopt --check; then echo 'legacy removal lost' >&2; exit 1; else [[ $? == 1 ]]; fi
[[ ! -e $tmp/machine && ! -e $tmp/downloads ]]
"$FABRIC_DELIVERY" init
"$FABRIC_DELIVERY" init
echo '{"removed-addon":{"tier":"core","installOnUpdate":true},"presenter-cursor":{}}' >"$FABRIC_PLUGIN_INDEX"
other adopt
[[ ! -e $tmp/calls ]]
grep -qx old "$tmp/state/fabric/plugins-delivered"
jq -n --slurpfile p plugins/presenter-cursor/plugin.json '
  {($p[0].id): $p[0], optional: {tier:"addon"}, plain: {tier:"core"},
   extracted: {tier:"addon", fromCore:true}}' >"$FABRIC_PLUGIN_INDEX"
[[ $(adopt_plugins --check) == "presenter-cursor extracted" ]]
touch "$tmp/fail"
if adopt_plugins; then exit 1; fi
[[ $(other adopt --check) == "presenter-cursor extracted" ]]
rm "$tmp/fail"
adopt_plugins
[[ $(tail -1 "$tmp/calls") == "fabric/fabric-plugin-presenter-cursor fabric/fabric-plugin-extracted" ]]
[[ $(tail -1 "$tmp/downloads") == "fabric/fabric-plugin-optional fabric/fabric-plugin-plain" ]]
[[ ! -e $tmp/packages/fabric-plugin-optional ]]
printf '%s\n' fabric-plugin-presenter-cursor fabric-plugin-extracted | "$FABRIC_DELIVERY" remove
rm "$tmp/packages/fabric-plugin-presenter-cursor" "$tmp/packages/fabric-plugin-extracted"
other adopt
[[ $(wc -l <"$tmp/calls") == 2 ]]
[[ $(tail -1 "$tmp/downloads") == *"fabric/fabric-plugin-presenter-cursor" ]]
touch "$tmp/offline"
if adopt_plugins; then exit 1; fi
rm "$tmp/offline"
adopt_plugins
echo '{"disabled":["presenter-cursor","optional"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
echo '{"optional":{"tier":"core","installOnUpdate":true},"plain":{},"extracted":{"tier":"addon","fromCore":true}}' >"$FABRIC_PLUGIN_INDEX"
adopt_plugins
[[ ! -e $tmp/packages/fabric-plugin-optional ]]
echo 'plugin adoption: ok'
# A package upgrade can change defaults while two users share the machine.
# One keeps a fork and disables a feature. The other follows the defaults.
system=$FABRIC_PLUGIN_SYSTEM
own=$XDG_DATA_HOME/fabric/plugins
mkdir -p "$system/optional" "$system/plain" "$own/plain"
touch "$own/plain/mine.lua" "$system/plain/old.lua" "$system/plain/new.lua" "$system/optional/keys.lua"
echo '{"id":"optional","api":1,"name":"Fixture","version":"1.0.0","hypr":"keys.lua"}' >"$system/optional/plugin.json"
echo '{"id":"plain","api":1,"name":"Fixture","version":"1.0.0","hypr":"old.lua"}' >"$system/plain/plugin.json"
echo '{"id":"plain","api":1,"name":"Fixture","version":"1.0.0","hypr":"mine.lua","requires":["optional"]}' >"$own/plain/plugin.json"
cp "$own/plain/plugin.json" "$tmp/fork-before"
cp "$XDG_CONFIG_HOME/fabric/plugins.json" "$tmp/choices-before"
touch "$tmp/packages/fabric-plugin-plain" "$tmp/packages/fabric-plugin-optional"
adopt_plugins
echo '{"id":"plain","api":1,"name":"Fixture","version":"1.0.0","hypr":"new.lua"}' >"$system/plain/plugin.json"
adopt_plugins
cmp "$tmp/fork-before" "$own/plain/plugin.json"
cmp "$tmp/choices-before" "$XDG_CONFIG_HOME/fabric/plugins.json"
bash bin/fabric-plugin list --json | jq -e '
  .plain.own and .plain.enabled and .plain.hypr == "mine.lua" and
  (.optional.enabled == false)' >/dev/null
bindings=$XDG_CONFIG_HOME/fabric/hypr/plugins.lua
grep -Fq "$own/plain/mine.lua" "$bindings"
if grep -Fq "$system/" "$bindings"; then exit 1; fi
XDG_CONFIG_HOME=$tmp/other/config XDG_DATA_HOME=$tmp/other/data XDG_STATE_HOME=$tmp/other/state \
  bash bin/fabric-plugin list --json | jq -e '
    (.plain.own == false) and .plain.hypr == "new.lua" and .optional.enabled' >/dev/null
# The fork's extra requirement must never remove an unrelated shared package.
bash bin/fabric-plugin remove optional <<<y
[[ -f $tmp/packages/fabric-plugin-plain && ! -e $tmp/packages/fabric-plugin-optional ]]
other adopt
[[ ! -e $tmp/packages/fabric-plugin-optional ]]
echo "plugin choices across package changes: ok"
# A local preference cannot influence another account's eligibility.
# The journal holds removals this catalogue no longer lists, so the entry has
# to say, as the packaged rule always does, that it is not one of them renamed.
echo '{"later":{"tier":"core","installOnUpdate":true,"renamedFrom":[]}}' >"$FABRIC_PLUGIN_INDEX"
echo '{"disabled":["later"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
adopt_plugins
[[ ! -e $tmp/packages/fabric-plugin-later ]]
[[ $(other adopt --check) == later ]]
# A removal before first delivery wins, including against a stale preview.
echo fabric-plugin-later | "$FABRIC_DELIVERY" remove
other adopt
[[ ! -e $tmp/packages/fabric-plugin-later ]]
# Checkout explicit omission, e.g. --plugins none.
echo '{"absent":{"tier":"core","installOnUpdate":true}}' >"$FABRIC_PLUGIN_INDEX"
"$FABRIC_DELIVERY" selected
other adopt
[[ ! -e $tmp/packages/fabric-plugin-absent ]]
echo '{"bad":{"tier":"core","installOnUpdate":true}}' >"$FABRIC_PLUGIN_INDEX"
echo '{' >"$XDG_CONFIG_HOME/fabric/plugins.json"
if adopt_plugins; then exit 1; fi
[[ ! -e $tmp/packages/fabric-plugin-bad ]]
state=$tmp/machine/plugin-delivery.json
chmod 666 "$state"
if other adopt; then exit 1; fi
chmod 644 "$state"
echo '{' >"$state"
if other adopt; then exit 1; fi
[[ ! -e $tmp/packages/fabric-plugin-bad ]]
mv "$state" "$state.damaged"
echo '{"promote":{"tier":"addon"}}' >"$FABRIC_PLUGIN_INDEX"
"$FABRIC_DELIVERY" fresh
echo '{"promote":{"tier":"core","installOnUpdate":true}}' >"$FABRIC_PLUGIN_INDEX"
[[ $(other adopt --check) == promote ]]
mkdir -p "$tmp/other/config/fabric"
echo '{' >"$tmp/other/config/fabric/features.json"
if other adopt; then exit 1; fi
[[ ! -e $tmp/packages/fabric-plugin-promote ]]
echo "delivery safety: ok"

# Rename regressions use independent machines and homes. The runner keeps
# going after a red case so one product failure cannot hide the other results.
rename_failures=0
run_rename_case() {
  local name=$1
  shift
  set +e
  "$@"
  local rc=$?
  set -e
  if (( rc == 0 )); then
    printf 'ok - %s\n' "$name"
  else
    printf 'not ok - %s (exit %d)\n' "$name" "$rc" >&2
    rename_failures=$((rename_failures + 1))
  fi
}

rename_fixture() {
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  export HOME=$tmp/home XDG_STATE_HOME=$tmp/state XDG_CONFIG_HOME=$tmp/config XDG_DATA_HOME=$tmp/data
  export FABRIC_PLUGIN_SYSTEM=$tmp/system FABRIC_PLUGIN_INDEX=$tmp/index.json
  export FABRIC_DELIVERY=$tmp/fabric-delivery FABRIC_SH=share/sh
  export FABRIC_TEST_PACKAGES=$tmp/packages FABRIC_TEST_PACMAN=$tmp/pacman
  export FABRIC_TEST_CALLS=$tmp/calls FABRIC_TEST_DOWNLOADS=$tmp/downloads
  export FABRIC_TEST_REMOVALS=$tmp/removals FABRIC_TEST_OFFLINE=$tmp/offline
  export FABRIC_TEST_FAIL=$tmp/fail FABRIC_TEST_CATALOGUE=$tmp/catalogue
  mkdir -p "$HOME" "$XDG_STATE_HOME/fabric" "$XDG_CONFIG_HOME/fabric" \
    "$XDG_DATA_HOME" "$FABRIC_PLUGIN_SYSTEM" "$FABRIC_TEST_PACKAGES" "$tmp/catalogue"
  cat >"$FABRIC_TEST_PACMAN" <<'STUB'
#!/usr/bin/env bash
set -eu
case $1 in
  -Qq) find "$FABRIC_TEST_PACKAGES" -type f -printf '%f\n' ;;
  -Q) [[ -f $FABRIC_TEST_PACKAGES/$2 ]] ;;
  -Rns)
    shift
    printf '%s\n' "$@" | tee -a "$FABRIC_TEST_REMOVALS" | "$FABRIC_DELIVERY" remove
    for pkg in "$@"; do rm -f "$FABRIC_TEST_PACKAGES/$pkg"; done ;;
  -Swdd)
    [[ $2 == --noconfirm ]]
    shift 2
    echo "$*" >>"$FABRIC_TEST_DOWNLOADS"
    [[ ! -f $FABRIC_TEST_OFFLINE ]] ;;
  -S)
    [[ $2 == --needed && $3 == --noconfirm ]]
    shift 3
    echo "$*" >>"$FABRIC_TEST_CALLS"
    [[ ! -f $FABRIC_TEST_FAIL ]] || exit 1
    for pkg in "$@"; do touch "$FABRIC_TEST_PACKAGES/${pkg#fabric/}"; done ;;
  -Syu)
    # A replaced package is on libalpm's remove list, so the real removal
    # hook (PreTransaction, Remove) fires for it as well.
    for manifest in "$FABRIC_TEST_CATALOGUE"/*/plugin.json; do
      for old in $(jq -r '.package.replaces // [] | .[]' "$manifest"); do
        [[ -f $FABRIC_TEST_PACKAGES/$old ]] || continue
        echo "$old" | "$FABRIC_DELIVERY" remove
        [[ ${2:-} != before-commit ]] || exit 1
        rm "$FABRIC_TEST_PACKAGES/$old"
        [[ ${2:-} != mid-commit ]] || exit 1
        touch "$FABRIC_TEST_PACKAGES/fabric-plugin-$(jq -r .id "$manifest")"
      done
    done ;;
  *) exit 2 ;;
esac
STUB
  chmod +x "$FABRIC_TEST_PACMAN"
  ln -s /usr/bin/false "$tmp/sudo"
  printf '%s\n' '#!/bin/sh' 'test "$1" = reload' >"$tmp/hyprctl"
  chmod +x "$tmp/hyprctl"
  export PATH=$tmp:/usr/bin:/bin
  sudo() {
    case $1 in
      /usr/lib/fabric/fabric-delivery) shift; "$FABRIC_DELIVERY" "$@" ;;
      pacman) shift; "$FABRIC_TEST_PACMAN" "$@" ;;
      *) return 2 ;;
    esac
  }
  export -f sudo
  adopt_plugins() { bash bin/fabric-plugin adopt "$@"; }
  other() {
    mkdir -p "$tmp/other/home" "$tmp/other/config/fabric" "$tmp/other/data" "$tmp/other/state"
    HOME=$tmp/other/home XDG_CONFIG_HOME=$tmp/other/config \
      XDG_DATA_HOME=$tmp/other/data XDG_STATE_HOME=$tmp/other/state \
      bash bin/fabric-plugin "$@"
  }
  sed -e "s|/var/lib/fabric|$tmp/machine|g" -e "s|/usr/bin/pacman|$tmp/pacman|g" \
      -e "s|/usr/share/fabric/plugin-index.json|$tmp/index.json|g" \
      -e "s|OWNER = 0|OWNER = $UID|" libexec/fabric-delivery >"$FABRIC_DELIVERY"
  chmod +x "$FABRIC_DELIVERY"
}

rename_plugin() {
  local root=$1 id=$2 widget=${3:-$2} version=${4:-1.0.0}
  local directory=$root/$id qml=${widget^}.qml name=$id
  if [[ $id == claude || $id == agents ]]; then name=Agents; fi
  mkdir -p "$directory"
  jq -n --arg id "$id" --arg name "$name" --arg version "$version" \
    --arg widget "$widget" --arg qml "$qml" \
    '{id:$id,name:$name,version:$version,api:1,tier:"core",fromCore:true,
      widgets:{($widget):$qml},hypr:"keys.lua"}
     + if $id == "agents" then {renamedFrom:["claude"],
         package:{replaces:["fabric-plugin-claude"]}} else {} end' >"$directory/plugin.json"
  printf 'import QtQuick\nItem {}\n' >"$directory/$qml"
  printf '%s\n' '-- synthetic fixture' >"$directory/keys.lua"
}

rename_index() {
  # The packaged rule, applied to exactly the manifests named.
  local manifest
  rm -rf "$tmp/published"
  for manifest in "$@"; do
    mkdir -p "$tmp/published/$(basename "$(dirname "$manifest")")"
    cp "$manifest" "$tmp/published/$(basename "$(dirname "$manifest")")/"
  done
  make -s plugin-index OUT="$FABRIC_PLUGIN_INDEX" PLUGINS="$tmp/published"
}

# The machine moves from the claude catalogue to the agents one.
rename_catalogue() {
  rm -rf "$tmp/catalogue/claude" "$FABRIC_PLUGIN_SYSTEM/claude"
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
}

rename_old_catalogue() {
  rename_fixture
  rename_plugin "$tmp/catalogue" claude claude 0.4.0
  rename_index "$tmp/catalogue/claude/plugin.json"
}

# Neither account has anything to adopt, nothing is installed by it.
rename_assert_quiet() {
  local rc pending
  for account in adopt_plugins "other adopt"; do
    rc=0
    pending=$($account --check) || rc=$?
    if [[ $rc != 1 || -n $pending ]]; then
      printf '%s: unexpected plan rc=%d pending=%s\n' "$account" "$rc" "$pending" >&2
      return 1
    fi
    $account
    $account
  done
  if [[ -e $FABRIC_TEST_CALLS ]]; then
    echo 'the package dummy observed an installation' >&2
    return 1
  fi
}

rename_assert_state() {
  local id=$1 expected=$2 reg
  reg=$(bash bin/fabric-plugin list --json)
  if ! jq -e --arg id "$id" --argjson expected "$expected" \
    'has($id) and .[$id].enabled == $expected' <<<"$reg" >/dev/null; then
    printf 'expected %s enabled=%s; registry=%s\n' "$id" "$expected" "$reg" >&2
    return 1
  fi
}

rename_disabled_old_id_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  "$FABRIC_DELIVERY" init
  printf '%s\n' '{"disabled":["claude"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  adopt_plugins
  adopt_plugins
  rename_assert_state agents false
)

rename_mixed_disabled_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  "$FABRIC_DELIVERY" init
  printf '%s\n' '{"disabled":["claude","agents"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  cp "$XDG_CONFIG_HOME/fabric/plugins.json" "$tmp/choices-before"
  adopt_plugins
  adopt_plugins
  rename_assert_state agents false
  cmp "$tmp/choices-before" "$XDG_CONFIG_HOME/fabric/plugins.json"
)

rename_old_fork_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" claude claude 0.4.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" claude claude 0.4.0
  rename_index "$tmp/catalogue/claude/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  "$FABRIC_DELIVERY" init
  bash bin/fabric-plugin fork claude
  own=$XDG_DATA_HOME/fabric/plugins/claude
  printf '%s\n' '-- personal old-fork marker' >>"$own/keys.lua"
  cp "$own/plugin.json" "$tmp/fork-manifest-before"
  cp "$own/keys.lua" "$tmp/fork-keys-before"
  rm -rf "$FABRIC_PLUGIN_SYSTEM/claude"
  rm -f "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  printf '%s\n' '{"disabled":[]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  adopt_plugins
  cmp "$tmp/fork-manifest-before" "$own/plugin.json"
  cmp "$tmp/fork-keys-before" "$own/keys.lua"
  reg=$(bash bin/fabric-plugin list --json)
  failed=0
  if ! jq -e '.claude.own and .claude.enabled' <<<"$reg" >/dev/null; then
    echo 'the old personal fork lost its priority or enabled state' >&2
    failed=1
  fi
  if ! jq -e '.agents.enabled == false' <<<"$reg" >/dev/null; then
    echo 'the new system plugin bypassed the old personal fork' >&2
    failed=1
  fi
  bindings=$XDG_CONFIG_HOME/fabric/hypr/plugins.lua
  grep -F "$own/keys.lua" "$bindings" >/dev/null
  if grep -F "$FABRIC_PLUGIN_SYSTEM/agents/keys.lua" "$bindings" >/dev/null; then
    echo 'the rename produced duplicate effective plugin bindings' >&2
    failed=1
  fi
  exit "$failed"
)

rename_new_fork_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  "$FABRIC_DELIVERY" init
  bash bin/fabric-plugin fork agents
  own=$XDG_DATA_HOME/fabric/plugins/agents
  printf '%s\n' '-- personal new-fork marker' >>"$own/keys.lua"
  cp "$own/plugin.json" "$tmp/fork-manifest-before"
  cp "$own/keys.lua" "$tmp/fork-keys-before"
  rename_plugin "$tmp/catalogue" agents agents 0.6.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.6.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  adopt_plugins
  cmp "$tmp/fork-manifest-before" "$own/plugin.json"
  cmp "$tmp/fork-keys-before" "$own/keys.lua"
  reg=$(bash bin/fabric-plugin list --json)
  jq -e --arg dir "$own" '.agents.own and .agents.enabled and .agents.dir == $dir' <<<"$reg" >/dev/null
  bindings=$XDG_CONFIG_HOME/fabric/hypr/plugins.lua
  grep -F "$own/keys.lua" "$bindings" >/dev/null
  if grep -F "$FABRIC_PLUGIN_SYSTEM/agents/keys.lua" "$bindings" >/dev/null; then
    echo 'the packaged plugin replaced the new personal fork' >&2
    exit 1
  fi
)

rename_removed_claude_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" claude claude 0.4.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" claude claude 0.4.0
  rename_index "$tmp/catalogue/claude/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  "$FABRIC_DELIVERY" init
  adopt_plugins
  bash bin/fabric-plugin remove claude <<<y
  [[ ! -e $FABRIC_TEST_PACKAGES/fabric-plugin-claude ]]
  jq -e '.removed | index("claude") != null' "$tmp/machine/plugin-delivery.json" >/dev/null
  rm -rf "$FABRIC_PLUGIN_SYSTEM/claude"
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  set +e
  pending=$(adopt_plugins --check)
  plan_rc=$?
  set -e
  adopt_plugins
  adopt_plugins
  other adopt
  failed=0
  if [[ -e $FABRIC_TEST_PACKAGES/fabric-plugin-agents ]]; then
    echo 'removed claude was resurrected as an installed agents package' >&2
    failed=1
  fi
  if [[ -f $FABRIC_TEST_CALLS ]] && grep -F 'fabric-plugin-agents' "$FABRIC_TEST_CALLS" >/dev/null; then
    echo 'the package dummy observed an agents installation after removal' >&2
    failed=1
  fi
  if (( plan_rc != 1 )) || [[ -n $pending ]]; then
    printf 'removal plan was not empty: rc=%d pending=%s\n' "$plan_rc" "$pending" >&2
    failed=1
  fi
  exit "$failed"
)

# Never offered under either id: the journal knows an unrelated catalogue.
rename_never_offered_control_case() (
  set -euo pipefail
  for start in init fresh; do
    rename_fixture
    rename_plugin "$tmp/catalogue" independent independent 1.0.0
    rename_index "$tmp/catalogue/independent/plugin.json"
    "$FABRIC_DELIVERY" "$start"
    rename_catalogue
    [[ $(adopt_plugins --check) == agents ]]
    touch "$FABRIC_TEST_FAIL"
    if adopt_plugins; then exit 1; fi
    [[ $(other adopt --check) == agents ]]
    rm "$FABRIC_TEST_FAIL"
    adopt_plugins
    [[ -f $FABRIC_TEST_PACKAGES/fabric-plugin-agents ]]
    [[ $(wc -l <"$FABRIC_TEST_CALLS") == 2 ]]
    rm "$FABRIC_TEST_CALLS"
    rename_assert_quiet
    rm -rf "$tmp"
  done
)

# init meets a machine with a past. An absent claude may have been removed
# before the journal existed, so its successor is not a new feature.
rename_conservative_init_case() (
  set -euo pipefail
  rename_old_catalogue
  echo claude >"$XDG_STATE_HOME/fabric/plugins-known"
  "$FABRIC_DELIVERY" init
  rename_catalogue
  rename_assert_quiet
  # Not even once the renamed plugin becomes a flagged default.
  jq '.agents.installOnUpdate = true' "$FABRIC_PLUGIN_INDEX" >"$tmp/flagged"
  mv "$tmp/flagged" "$FABRIC_PLUGIN_INDEX"
  rename_assert_quiet
  [[ $(<"$XDG_STATE_HOME/fabric/plugins-known") == claude ]]
)

# A fresh machine left claude out. A rename alone offers nothing, a later
# promotion to a flagged default still arrives, as it does without a rename.
rename_fresh_case() (
  set -euo pipefail
  rename_old_catalogue
  "$FABRIC_DELIVERY" fresh
  rename_catalogue
  rename_assert_quiet
  jq '.agents.installOnUpdate = true' "$FABRIC_PLUGIN_INDEX" >"$tmp/flagged"
  mv "$tmp/flagged" "$FABRIC_PLUGIN_INDEX"
  [[ $(adopt_plugins --check) == agents ]]
  adopt_plugins
  [[ -f $FABRIC_TEST_PACKAGES/fabric-plugin-agents ]]
)

# Without a journal personal files decide nothing for the machine, and a
# damaged journal stops adoption without a package operation.
rename_missing_and_damaged_history_case() (
  set -euo pipefail
  rename_old_catalogue
  rename_catalogue
  rename_assert_quiet
  rm -rf "$tmp/machine"
  echo unrelated >"$XDG_STATE_HOME/fabric/plugins-known"
  echo unrelated >"$XDG_STATE_HOME/fabric/plugins-delivered"
  rename_assert_quiet
  state=$tmp/machine/plugin-delivery.json
  for damage in '{' '{"schema":1,"known":[],"delivered":[]}' '{"schema":2}'; do
    echo "$damage" >"$state"
    if adopt_plugins; then exit 1; fi
    if other adopt; then exit 1; fi
    [[ $(<"$state") == "$damage" && ! -e $FABRIC_TEST_CALLS ]]
  done
)

rename_package_upgrade_case() (
  set -euo pipefail
  rename_old_catalogue
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  "$FABRIC_DELIVERY" init
  adopt_plugins
  rename_catalogue
  # The new catalogue is there while the old package still is: pacman's own
  # upgrade replaces it, adoption must not install into the conflict.
  rename_assert_quiet
  # Interrupted after the hook, before the commit. The retry replaces it.
  if "$FABRIC_TEST_PACMAN" -Syu before-commit; then exit 1; fi
  jq -e '.removed == ["claude"]' "$tmp/machine/plugin-delivery.json" >/dev/null
  rename_assert_quiet
  [[ -f $FABRIC_TEST_PACKAGES/fabric-plugin-claude ]]
  "$FABRIC_TEST_PACMAN" -Syu
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  [[ -f $FABRIC_TEST_PACKAGES/fabric-plugin-agents && ! -e $FABRIC_TEST_PACKAGES/fabric-plugin-claude ]]
  rename_assert_quiet
  rename_assert_state agents true
  # The installed successor proves that nobody removed the plugin.
  jq -e '.removed == [] and (.known | index("agents"))' "$tmp/machine/plugin-delivery.json" >/dev/null
  # A deliberate removal afterwards counts as before.
  bash bin/fabric-plugin remove agents <<<y
  rm -rf "$FABRIC_PLUGIN_SYSTEM/agents"
  rename_assert_quiet
  [[ ! -e $FABRIC_TEST_PACKAGES/fabric-plugin-agents ]]
)

# pacman dies between removing the old and unpacking the new package. The
# journal cannot tell this from a removal: nothing comes back by itself, an
# explicit installation is respected.
rename_interrupted_commit_case() (
  set -euo pipefail
  rename_old_catalogue
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  "$FABRIC_DELIVERY" init
  rename_catalogue
  if "$FABRIC_TEST_PACMAN" -Syu mid-commit; then exit 1; fi
  rename_assert_quiet
  jq -e '.removed == ["agents","claude"]' "$tmp/machine/plugin-delivery.json" >/dev/null
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_assert_quiet
  [[ -f $FABRIC_TEST_PACKAGES/fabric-plugin-agents ]]
  rename_assert_state agents true
)

# One account's old disable keeps its own adoption from installing agents
# and says nothing about the other account's.
rename_user_separation_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" independent independent 1.0.0
  rename_index "$tmp/catalogue/independent/plugin.json"
  "$FABRIC_DELIVERY" fresh
  rename_catalogue
  printf '%s\n' '{"disabled":["claude"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  cp "$XDG_CONFIG_HOME/fabric/plugins.json" "$tmp/choices-before"
  if adopt_plugins --check; then exit 1; else [[ $? == 1 ]]; fi
  adopt_plugins
  [[ ! -e $FABRIC_TEST_CALLS ]]
  if grep -Eq 'claude|agents' "$tmp/machine/plugin-delivery.json"; then
    echo 'a personal choice reached the machine journal' >&2
    exit 1
  fi
  [[ $(other adopt --check) == agents ]]
  other adopt
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  other list --json | jq -e '.agents.enabled' >/dev/null
  rename_assert_state agents false
  other disable agents
  other enable agents
  rename_assert_state agents false
  bash bin/fabric-plugin enable agents
  other disable agents
  rename_assert_state agents true
  bash bin/fabric-plugin disable agents
  jq -e '.disabled | index("claude")' "$XDG_CONFIG_HOME/fabric/plugins.json" >/dev/null
)

# An explicit later choice also counts before the package is there.
rename_enabled_before_delivery_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" independent independent 1.0.0
  rename_index "$tmp/catalogue/independent/plugin.json"
  "$FABRIC_DELIVERY" fresh
  rename_catalogue
  printf '%s\n' '{"disabled":["claude"],"enabled":["agents"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  [[ $(adopt_plugins --check) == agents ]]
)

# Only the packaged index speaks for the machine, and an ambiguous one is
# refused before any package operation or journal change.
rename_trust_case() (
  set -euo pipefail
  rename_old_catalogue
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  "$FABRIC_DELIVERY" init
  bash bin/fabric-plugin list >/dev/null
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" claude claude 0.4.0
  bash bin/fabric-plugin remove claude <<<y
  rename_plugin "$tmp/catalogue" independent independent 1.0.0
  rename_index "$tmp/catalogue/independent/plugin.json"
  mkdir -p "$XDG_DATA_HOME/fabric/plugins"
  rename_plugin "$XDG_DATA_HOME/fabric/plugins" independent independent 9.0.0
  personal=$XDG_DATA_HOME/fabric/plugins/independent/plugin.json
  jq '.renamedFrom = ["claude"] | .package.replaces = ["fabric-plugin-claude"]' "$personal" >"$tmp/personal"
  mv "$tmp/personal" "$personal"
  [[ $(adopt_plugins --check) == independent ]]
  cp "$tmp/machine/plugin-delivery.json" "$tmp/journal-before"
  for index in '{"a":{"renamedFrom":["claude"]},"b":{"renamedFrom":["claude"]}}' \
               '{"a":{"renamedFrom":["b"]},"b":{"renamedFrom":["a"]}}' \
               '{"a":{"renamedFrom":["a"]}}' '{"a":{"renamedFrom":"claude"}}'; do
    echo "$index" >"$FABRIC_PLUGIN_INDEX"
    if "$FABRIC_DELIVERY" check "$FABRIC_PLUGIN_INDEX"; then exit 1; fi
    if "$FABRIC_DELIVERY" apply; then exit 1; fi
    if other adopt; then exit 1; fi
  done
  cmp "$tmp/journal-before" "$tmp/machine/plugin-delivery.json"
  [[ ! -e $FABRIC_TEST_CALLS ]]
)

# A catalogue the helper cannot rely on plans, installs and records nothing,
# for neither account. A personal manifest does not make up for it.
index_unreliable_case() (
  set -euo pipefail
  rename_old_catalogue
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  "$FABRIC_DELIVERY" init
  echo fabric-plugin-claude | "$FABRIC_DELIVERY" remove
  rm "$FABRIC_TEST_PACKAGES/fabric-plugin-claude"
  rename_catalogue
  good=$(<"$FABRIC_PLUGIN_INDEX")
  rename_plugin "$XDG_DATA_HOME/fabric/plugins" agents agents 9.0.0
  printf '%s\n' '{"disabled":["claude"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  cp "$XDG_CONFIG_HOME/fabric/plugins.json" "$tmp/choices-before"
  cp "$tmp/machine/plugin-delivery.json" "$tmp/journal-before"
  flagged='"tier":"core","installOnUpdate":true'
  for index in '' '{' '[]' '{}' '{"new":[]}' "{\"new\":{$flagged},\"new\":{$flagged}}" \
               "{\"new\":{$flagged},\"../x\":{}}" "{\"new\":{$flagged,\"renamedFrom\":null}}" \
               "{\"new\":{$flagged,\"renamedFrom\":[\"old\",\"old\"]}}" \
               "{\"new\":{$flagged,\"renamedFrom\":[\"new\"]}}" \
               "{\"new\":{$flagged,\"renamedFrom\":[\"old\"]},\"b\":{\"renamedFrom\":[\"old\"]}}" \
               '{"new":{"tier":"core","installOnUpdate":"yes"}}' '{"new":{"tier":"other"}}' \
               "{\"agents\":{$flagged}}" '{"agents":{"tier":"core","fromCore":true}}'; do
    echo "$index" >"$FABRIC_PLUGIN_INDEX"
    for run in "$FABRIC_DELIVERY check $FABRIC_PLUGIN_INDEX" "$FABRIC_DELIVERY apply" \
               "adopt_plugins --check" adopt_plugins "other adopt --check" "other adopt"; do
      rc=0
      out=$($run 2>/dev/null) || rc=$?
      if [[ $rc == 0 || -n $out ]]; then
        printf 'accepted by %s: %s\n' "$run" "$index" >&2
        exit 1
      fi
    done
    [[ ! -e $FABRIC_TEST_CALLS && ! -e $FABRIC_TEST_DOWNLOADS ]]
    cmp "$tmp/journal-before" "$tmp/machine/plugin-delivery.json"
    cmp "$tmp/choices-before" "$XDG_CONFIG_HOME/fabric/plugins.json"
  done
  # Repaired: the removal still holds, twice and for both accounts.
  echo "$good" >"$FABRIC_PLUGIN_INDEX"
  rename_assert_quiet
  [[ ! -e $FABRIC_TEST_PACKAGES/fabric-plugin-agents ]]
  rename_assert_state agents false
)

# The installed manifest shows that the catalogue lost the rename. Nothing
# else is delivered from it either, and the repair resumes normal delivery.
index_incomplete_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  "$FABRIC_DELIVERY" init
  printf '%s\n' '{"disabled":["claude"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  rename_plugin "$tmp/catalogue" independent independent 1.0.0
  cp "$tmp/machine/plugin-delivery.json" "$tmp/journal-before"
  rename_index "$tmp/catalogue/independent/plugin.json"
  for run in "adopt_plugins --check" adopt_plugins "other adopt --check" "other adopt"; do
    if $run; then echo "accepted by $run" >&2; exit 1; fi
  done
  rename_assert_state agents false
  [[ ! -e $FABRIC_TEST_CALLS ]]
  cmp "$tmp/journal-before" "$tmp/machine/plugin-delivery.json"
  rename_index "$tmp/catalogue/agents/plugin.json" "$tmp/catalogue/independent/plugin.json"
  [[ $(adopt_plugins --check) == independent ]]
  adopt_plugins
  other adopt
  [[ $(<"$FABRIC_TEST_CALLS") == fabric/fabric-plugin-independent ]]
  rename_assert_state agents false
  other list --json | jq -e '.agents.enabled' >/dev/null
)

rename_explicit_later_enable_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_index "$tmp/catalogue/agents/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents"
  "$FABRIC_DELIVERY" init
  printf '%s\n' '{"disabled":["claude"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  adopt_plugins
  bash bin/fabric-plugin list --json | jq -e 'has("agents")' >/dev/null
  bash bin/fabric-plugin enable agents
  rename_assert_state agents true
  jq -e '.disabled | index("claude") != null' "$XDG_CONFIG_HOME/fabric/plugins.json" >/dev/null
  adopt_plugins
  rename_assert_state agents true
  bash bin/fabric-plugin disable agents
  adopt_plugins
  rename_assert_state agents false
  bash bin/fabric-plugin enable agents
  adopt_plugins
  rename_assert_state agents true
  bash bin/fabric-plugin disable agents
  adopt_plugins
  rename_assert_state agents false
)

rename_repeat_fresh_and_users_case() (
  set -euo pipefail
  rename_fixture
  rename_plugin "$tmp/catalogue" agents agents 0.5.0
  rename_plugin "$tmp/catalogue" independent independent 1.0.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" agents agents 0.5.0
  rename_plugin "$FABRIC_PLUGIN_SYSTEM" independent independent 1.0.0
  rename_index "$tmp/catalogue/agents/plugin.json" "$tmp/catalogue/independent/plugin.json"
  touch "$FABRIC_TEST_PACKAGES/fabric-plugin-agents" "$FABRIC_TEST_PACKAGES/fabric-plugin-independent"
  "$FABRIC_DELIVERY" init
  printf '%s\n' '{"disabled":["agents"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
  printf '%s\n' '{"left":["clock"],"center":["weather"],"right":["tray"],"indicators":{"lidAwake":"~/bin/lid"}}' \
    >"$XDG_CONFIG_HOME/fabric/bar.json"
  cp "$XDG_CONFIG_HOME/fabric/bar.json" "$tmp/bar-before"
  adopt_plugins
  adopt_plugins
  rename_assert_state agents false
  rename_assert_state independent true
  other list --json | jq -e '.agents.enabled and .independent.enabled' >/dev/null
  other disable independent
  other adopt
  other list --json | jq -e '.agents.enabled and (.independent.enabled == false)' >/dev/null
  rename_assert_state agents false
  rename_assert_state independent true
  cmp "$tmp/bar-before" "$XDG_CONFIG_HOME/fabric/bar.json"
  [[ ! -e $FABRIC_TEST_CALLS ]]
)

run_rename_case 'T01 disabled claude remains disabled through repeated adopt' rename_disabled_old_id_case
run_rename_case 'T04 mixed old and new disabled IDs are idempotent' rename_mixed_disabled_case
run_rename_case 'T05 old personal fork retains priority without duplicate delivery' rename_old_fork_case
run_rename_case 'T05 new personal fork retains priority and contents' rename_new_fork_case
run_rename_case 'T06 removed claude is not reinstalled as agents' rename_removed_claude_case
run_rename_case 'T06/M05 never offered under either ID follows normal delivery' rename_never_offered_control_case
run_rename_case 'M05 conservative init does not offer a renamed plugin' rename_conservative_init_case
run_rename_case 'M05 fresh machine keeps later promotions eligible' rename_fresh_case
run_rename_case 'M05 legacy, missing and damaged history install nothing' rename_missing_and_damaged_history_case
run_rename_case 'M04/M09 package upgrade, interruption and later removal' rename_package_upgrade_case
run_rename_case 'M09 commit interrupted after the old package went' rename_interrupted_commit_case
run_rename_case 'M06 personal choices stay personal across adoption' rename_user_separation_case
run_rename_case 'M02 explicit choice counts before delivery' rename_enabled_before_delivery_case
run_rename_case 'M08 personal manifests and ambiguous indexes decide nothing' rename_trust_case
run_rename_case 'I04/I08 unreliable catalogue plans and records nothing' index_unreliable_case
run_rename_case 'I02/I08 incomplete catalogue is refused until repaired' index_incomplete_case
run_rename_case 'T08 explicit later enable and disable survive adopt' rename_explicit_later_enable_case
run_rename_case 'T09 repeat, fresh state, layout and user isolation' rename_repeat_fresh_and_users_case

if (( rename_failures > 0 )); then
  printf '%d plugin rename regression case(s) failed\n' "$rename_failures" >&2
  exit 1
fi
echo 'plugin rename adoption: ok'
