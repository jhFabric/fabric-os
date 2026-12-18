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
