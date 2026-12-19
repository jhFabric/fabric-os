#!/usr/bin/env bash
# Exercise the update transaction without touching the host package database.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_STATE_HOME=$tmp/state XDG_CONFIG_HOME=$tmp/config XDG_DATA_HOME=$tmp/data
export FABRIC_PLUGIN_SYSTEM=$tmp/system FABRIC_PLUGIN_INDEX=$tmp/index.json
mkdir -p "$tmp/state/fabric"
jq -n --slurpfile p plugins/presenter-cursor/plugin.json '
  {($p[0].id): $p[0], optional: {tier:"addon"}, plain: {tier:"core"},
   extracted: {tier:"addon", fromCore:true}}' >"$FABRIC_PLUGIN_INDEX"
pacman() { [[ $1 == -Q && -f $HOME/$2 ]]; }
sudo() {
  if [[ $1 == pacman && $2 == -Swdd && $3 == --noconfirm ]]; then
    shift 3
    echo "$*" >>"$HOME/downloads"
    [[ ! -f $HOME/offline ]]
    return
  fi
  [[ $1 == pacman && $2 == -S && $3 == --needed && $4 == --noconfirm ]] || return 2
  shift 4
  echo "$*" >>"$HOME/calls"
  [[ ! -f $HOME/fail ]] || return 1
  for pkg in "$@"; do touch "$HOME/$pkg"; done
}
hyprctl() { :; }
export -f pacman sudo hyprctl
adopt_plugins() { bash bin/fabric-plugin adopt "$@"; }
[[ $(adopt_plugins --check) == "presenter-cursor extracted" ]]
[[ ! -e $tmp/downloads ]]
echo presenter-cursor >"$tmp/state/fabric/plugins-known"
touch "$tmp/fail"
if adopt_plugins; then exit 1; fi
[[ $(adopt_plugins --check) == "presenter-cursor extracted" ]]
rm "$tmp/fail"
adopt_plugins
[[ $(tail -1 "$tmp/calls") == "fabric-plugin-presenter-cursor fabric-plugin-extracted" ]]
[[ $(tail -1 "$tmp/downloads") == "fabric/fabric-plugin-optional fabric/fabric-plugin-plain" ]]
[[ ! -e $tmp/fabric-plugin-optional ]]
rm "$tmp/fabric-plugin-presenter-cursor"
adopt_plugins
[[ $(wc -l <"$tmp/calls") == 2 ]]
[[ $(tail -1 "$tmp/downloads") == *"fabric/fabric-plugin-presenter-cursor" ]]
rm "$tmp/state/fabric/plugins-delivered"
touch "$tmp/fabric-plugin-presenter-cursor"
adopt_plugins
[[ $(wc -l <"$tmp/calls") == 2 ]]
grep -qx presenter-cursor "$tmp/state/fabric/plugins-delivered"
touch "$tmp/offline"
if adopt_plugins; then exit 1; fi
rm "$tmp/offline"
adopt_plugins
mkdir -p "$XDG_CONFIG_HOME/fabric"
echo '{"disabled":["presenter-cursor","optional"]}' >"$XDG_CONFIG_HOME/fabric/plugins.json"
rm "$tmp/state/fabric/plugins-delivered" "$tmp/fabric-plugin-presenter-cursor"
adopt_plugins
[[ ! -e $tmp/fabric-plugin-presenter-cursor ]]
[[ $(tail -1 "$tmp/downloads") == *"fabric/fabric-plugin-presenter-cursor" ]]
echo "plugin adoption: ok"

# A package upgrade can change defaults while two users share the machine.
# One keeps a fork and disables a feature. The other follows the defaults.
system=$FABRIC_PLUGIN_SYSTEM
own=$XDG_DATA_HOME/fabric/plugins
mkdir -p "$system/optional" "$system/plain" "$own/plain"
echo '{"id":"optional","api":1,"hypr":"keys.lua"}' >"$system/optional/plugin.json"
echo '{"id":"plain","api":1,"hypr":"old.lua"}' >"$system/plain/plugin.json"
echo '{"id":"plain","api":1,"hypr":"mine.lua"}' >"$own/plain/plugin.json"
cp "$own/plain/plugin.json" "$tmp/fork-before"
cp "$XDG_CONFIG_HOME/fabric/plugins.json" "$tmp/choices-before"
touch "$tmp/fabric-plugin-plain" "$tmp/fabric-plugin-optional"
adopt_plugins
echo '{"id":"plain","api":1,"hypr":"new.lua"}' >"$system/plain/plugin.json"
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
echo "plugin choices across package changes: ok"
