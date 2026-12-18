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
echo presenter-cursor >"$tmp/state/fabric/plugins-known"
touch "$tmp/fail"
if adopt_plugins; then exit 1; fi
[[ $(adopt_plugins --check) == "presenter-cursor extracted" ]]
rm "$tmp/fail"
adopt_plugins
[[ $(tail -1 "$tmp/calls") == "fabric-plugin-presenter-cursor fabric-plugin-extracted" ]]
rm "$tmp/fabric-plugin-presenter-cursor"
adopt_plugins
[[ $(wc -l <"$tmp/calls") == 2 ]]
rm "$tmp/state/fabric/plugins-delivered"
touch "$tmp/fabric-plugin-presenter-cursor"
adopt_plugins
[[ $(wc -l <"$tmp/calls") == 2 ]]
grep -qx presenter-cursor "$tmp/state/fabric/plugins-delivered"
echo "plugin adoption: ok"
