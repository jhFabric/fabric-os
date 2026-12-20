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
echo '{"later":{"tier":"core","installOnUpdate":true}}' >"$FABRIC_PLUGIN_INDEX"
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
