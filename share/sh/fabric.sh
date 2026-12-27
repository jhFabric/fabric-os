# shellcheck shell=bash
#
# Fabric OS :: the shared functions of Fabric's bash commands and of the
# plugins' scripts. Installed as /usr/share/fabric/sh/fabric.sh; a script
# sources it right after its `set` line:
#
#   . "${FABRIC_SH:-/usr/share/fabric/sh}/fabric.sh"
#
# FABRIC_SH points at a checkout's share/sh for tests. This is an API: the
# plugins in ~/.local/share/fabric/plugins use it too, so a function changes
# its meaning only with an entry in the CHANGELOG. Names: fab_* for
# functions, FABRIC_* for variables.
#
# Paths (the XDG variables get their defaults here as well):
#   FABRIC_CONFIG  ~/.config/fabric        FABRIC_STATE  ~/.local/state/fabric
#   FABRIC_CACHE   ~/.cache/fabric         FABRIC_RUNTIME $XDG_RUNTIME_DIR
#
# Messages:
#   fab_die MSG…            "<command>: MSG" on stderr (red on a terminal), exit 1
#   fab_fail MSG…           a notification (title FABRIC_TITLE, else the app
#                           name), then fab_die: for commands started from the
#                           menu or a key, which have no terminal
#   fab_warn MSG…           "<command>: MSG" on stderr, no exit
#   fab_step MSG…           a step header: "==> MSG"
#   fab_dim MSG…            a dimmed line on a terminal
#   fab_notify [notify-send options] TITLE [BODY]
#                           a notification from "Fabric OS" (FABRIC_APP, or an
#                           -a of the caller's, names another); never fails,
#                           waits 2 s at most (so no -A and no --wait)
#   fab_say TITLE BODY      on a terminal: printed; else a notification
#   fab_usage [CODE]        the script's header comment as its help; with
#                           CODE, exits with it (CODE ≠ 0: on stderr)
#                           "fabric-… --help" is answered by this file itself
#   fab_confirm QUESTION    [y/N]; true on y
#
# Files:
#   fab_write FILE          stdin to FILE atomically (a temp file in the same
#                           folder, then mv; the folder is made)
#   fab_json_set FILE FILTER [jq arguments…]
#                           FILTER over FILE's object ({} when the file is
#                           missing), refusing invalid input and unsafe links
#
# Packages and privileges:
#   fab_installed PKG…      true when every package is installed
#   fab_pkg_install [--aur] [--noconfirm] PKG…
#                           the missing ones: pacman, or fabric-yay for the AUR
#   fab_need_sudo [MSG]     ask for sudo now (sudo -v), else fab_die MSG
#   fab_sudo_keepalive [MSG]
#                           fab_need_sudo, then refresh sudo in the
#                           background until the script ends, so a step
#                           after a long one (dd on a slow stick) does not
#                           ask again; sets the EXIT trap (a script with its
#                           own EXIT trap calls fab_sudo_keepalive_stop in it)
#
# Devices:
#   fab_watch_device DEV [SECONDS]
#                           in the background until the script ends: when
#                           requests wait on DEV and none completes for SECONDS
#                           (60), say on stderr that it no longer responds and
#                           to unplug it; fab_watch_device_stop ends it early
#   fab_mountpoints DEV     the mount points of DEV and its partitions, one
#                           per line, as they are (spaces unescaped)
#   fab_unmount_device [-q] DEV
#                           unmount all of DEV: as the file manager does
#                           first (gio, so Nautilus lets go), then sudo
#                           umount; false when something stays mounted,
#                           with what still uses it on stderr (not with -q)
#
# Desktop:
#   fab_launch CMD…         detached, as its own app unit (uwsm app), quiet
#   fab_exec CMD…           the same in place of the script: does not return
#   fab_in_terminal CLASS TITLE CMD…
#                           fab_exec in a terminal window of its own, with this
#                           window class and title ("" for either: the
#                           terminal's own), in the current folder
#   fab_ipc TARGET FN [ARG…]  call Fabric's shell (qs -c fabric ipc call); the
#                           answer's last line on stdout
#   fab_hypr_reload         hyprctl reload, quiet, never fails
#   fab_focused_monitor     the focused monitor's name
#
# Hardware:
#   fab_gpu                 the GPU programs compute on, as KIND<TAB>GIB:
#                           nvidia or amd (a separate one, GIB its own memory),
#                           shared (in the processor, GIB 0) or none

[[ -n ${FABRIC_SH_LOADED:-} ]] && return 0
FABRIC_SH_LOADED=1

FABRIC_NAME=${FABRIC_NAME:-${0##*/}}
: "${XDG_CONFIG_HOME:=$HOME/.config}" "${XDG_STATE_HOME:=$HOME/.local/state}"
: "${XDG_CACHE_HOME:=$HOME/.cache}" "${XDG_DATA_HOME:=$HOME/.local/share}"
: "${XDG_RUNTIME_DIR:=/run/user/$UID}"
# shellcheck disable=SC2034  # used by the scripts that source this file
FABRIC_CONFIG=$XDG_CONFIG_HOME/fabric
# shellcheck disable=SC2034
FABRIC_STATE=$XDG_STATE_HOME/fabric
# shellcheck disable=SC2034
FABRIC_CACHE=$XDG_CACHE_HOME/fabric
# shellcheck disable=SC2034
FABRIC_RUNTIME=$XDG_RUNTIME_DIR

# --- messages ---------------------------------------------------------------

fab_warn() { printf '%s: %s\n' "$FABRIC_NAME" "$*" >&2; }

fab_die() {
  if [[ -t 2 ]]; then printf '\e[31m%s: %s\e[0m\n' "$FABRIC_NAME" "$*" >&2
  else fab_warn "$*"; fi
  exit 1
}

fab_notify() {
  command -v notify-send >/dev/null || return 0
  timeout -k 1 2 notify-send -a "${FABRIC_APP:-Fabric OS}" "$@" >/dev/null 2>&1 || true
}

fab_fail() {
  fab_notify "${FABRIC_TITLE:-${FABRIC_APP:-Fabric OS}}" "$*"
  fab_die "$*"
}

fab_step() { printf '\n==> %s\n' "$*"; }

fab_dim() {
  if [[ -t 1 ]]; then printf '\e[2m%s\e[0m\n' "$*"; else printf '%s\n' "$*"; fi
}

fab_say() {
  if [[ -t 2 ]]; then printf '%s: %s\n' "$1" "${2:-}" >&2
  else fab_notify "$1" "${2:-}"; fi
}

# The comment block after the shebang, without shellcheck directives and
# the blank comment lines around it.
fab_usage() {
  local text
  text=$(awk 'NR == 1 { next } /^#/ { if ($0 ~ /^# *shellcheck /) next
                                       sub(/^# ?/, ""); print; next } { exit }' "$0" |
         sed -e '/./,$!d' | sed -e ':a' -e '/^\n*$/{$d;N;ba' -e '}')
  if [[ -n ${1:-} && $1 != 0 ]]; then printf '%s\n' "$text" >&2; exit "$1"; fi
  printf '%s\n' "$text"
  [[ -z ${1:-} ]] || exit 0
}

fab_confirm() {
  local answer
  read -rp "$1 [y/N] " answer
  [[ $answer == [yY]* ]]
}

# --- files ------------------------------------------------------------------

fab_write() {
  local file=$1 tmp
  mkdir -p "$(dirname "$file")" || return 1
  tmp=$(mktemp "$file.XXXXXX") || return 1
  if cat >"$tmp" && mv -f "$tmp" "$file"; then return 0; fi
  rm -f "$tmp"
  return 1
}

fab_json_set() {
  local file=$1 filter=$2 old='{}'
  shift 2
  local result
  [[ ! -L $file ]] || return 1
  if [[ -e $file ]]; then
    [[ -f $file ]] || return 1
    old=$(jq -ces 'select(length == 1) | .[0] | objects' "$file" 2>/dev/null) || return 1
  fi
  result=$(jq -e "$@" "$filter" <<<"$old" 2>/dev/null) || return 1
  result=$(jq -es 'select(length == 1) | .[0] | objects' <<<"$result") || return 1
  printf '%s\n' "$result" | fab_write "$file"
}

# --- packages and privileges ------------------------------------------------

fab_installed() { pacman -Qq "$@" >/dev/null 2>&1; }

fab_pkg_install() {
  local aur=0 confirm=() p missing=()
  while [[ ${1:-} == --* ]]; do
    case $1 in
      --aur) aur=1 ;;
      --noconfirm) confirm=(--noconfirm) ;;
      *) fab_die "fab_pkg_install: unknown option $1" ;;
    esac
    shift
  done
  for p in "$@"; do fab_installed "$p" || missing+=("$p"); done
  (( ${#missing[@]} )) || return 0
  if (( aur )); then fabric-yay -S --needed "${confirm[@]}" "${missing[@]}"
  else sudo pacman -S --needed "${confirm[@]}" "${missing[@]}"; fi
}

fab_need_sudo() { sudo -v || fab_die "${1:-sudo is needed for this}"; }

# sudo forgets the password after its timestamp_timeout (5 minutes on
# Arch). A step after a long one then asks again, unseen in a window left
# alone, and the command looks hung. The refresher ends with the shell that
# started it (EXIT trap), or by itself once that shell is gone or sudo no
# longer refreshes without a password. FABRIC_SUDO_REFRESH: seconds between
# refreshes (tests).
fab_sudo_keepalive() {
  fab_need_sudo "${1:-}"
  [[ -n ${FABRIC_SUDO_KEEPER:-} ]] && kill -0 "$FABRIC_SUDO_KEEPER" 2>/dev/null && return 0
  local owner=$BASHPID
  (
    while sleep "${FABRIC_SUDO_REFRESH:-50}"; do
      kill -0 "$owner" 2>/dev/null || exit 0
      sudo -n -v 2>/dev/null || exit 0
    done
  ) </dev/null >/dev/null 2>&1 &
  FABRIC_SUDO_KEEPER=$!
  trap fab_sudo_keepalive_stop EXIT
}

fab_sudo_keepalive_stop() {
  [[ -n ${FABRIC_SUDO_KEEPER:-} ]] && kill "$FABRIC_SUDO_KEEPER" 2>/dev/null
  FABRIC_SUDO_KEEPER=
  return 0
}

# --- devices ----------------------------------------------------------------

# A USB stick whose controller freezes stops completing writes; the kernel
# resets it every half minute and gives up on each write only after minutes,
# while dd waits in the kernel (state D, unkillable) without a word. The
# watcher reads the device's counters (/sys/block/NAME/stat: fields 3 and 7
# sectors read and written, field 9 requests in flight) every 2 s. It ends
# with the shell that started it, or when the device is gone. FABRIC_SYSFS:
# /sys (tests).
fab_watch_device() {
  local name=${1##*/} limit=${2:-60} owner=$BASHPID
  local stat=${FABRIC_SYSFS:-/sys}/block/$name/stat
  [[ -r $stat ]] || return 0
  fab_watch_device_stop
  (
    last="" since=$SECONDS warned=0
    while sleep 2; do
      kill -0 "$owner" 2>/dev/null || exit 0
      read -r -a s 2>/dev/null <"$stat" || exit 0
      if [[ ${s[2]}:${s[6]} != "$last" || ${s[8]} == 0 ]]; then
        last=${s[2]}:${s[6]} since=$SECONDS warned=0
      elif (( !warned && SECONDS - since >= limit )); then
        printf '\n\e[33m%s: %s has answered nothing for %d s although requests wait: it does not respond any more (the kernel keeps resetting it: journalctl -k). Unplug it, and this step stops with an error; plug it in again after a few seconds and start again.\e[0m\n' \
          "$FABRIC_NAME" "$name" "$((SECONDS - since))" >&2
        warned=1
      fi
    done
  ) </dev/null &
  FABRIC_WATCHER=$!
}

fab_watch_device_stop() {
  [[ -n ${FABRIC_WATCHER:-} ]] && kill "$FABRIC_WATCHER" 2>/dev/null
  FABRIC_WATCHER=
  return 0
}

# lsblk's JSON keeps a mount point as it is; its list output escapes spaces.
fab_mountpoints() {
  lsblk -Jpo PATH,MOUNTPOINTS "$1" 2>/dev/null |
    jq -r '.. | objects | .mountpoints? // empty | .[] | select(. != null and . != "[SWAP]")'
}

# The desktop mounts a stick on plug-in and the file manager keeps its
# folder open: a plain umount then fails with "target is busy". gio unmounts
# the way the file manager's eject does, which tells Nautilus to let go.
fab_unmount_device() {
  local mp left quiet=0
  [[ ${1:-} == -q ]] && { quiet=1; shift; }
  while IFS= read -r mp; do
    [[ -n $mp ]] || continue
    command -v gio >/dev/null && gio mount -u "$mp" >/dev/null 2>&1
    mountpoint -q "$mp" 2>/dev/null && sudo umount "$mp" 2>/dev/null
  done < <(fab_mountpoints "$1")
  left=$(fab_mountpoints "$1")
  [[ -z $left ]] && return 0
  ((quiet)) && return 1
  while IFS= read -r mp; do
    fab_warn "still mounted and in use: $mp"
    if command -v fuser >/dev/null; then
      # fuser -v: a header, the path, then USER PID ACCESS COMMAND per
      # process (the mount itself has "kernel" for its PID). A Nautilus
      # window that shows the stick blocks even gio; its eject button
      # would power a USB stick off, so it is not the way out here.
      fuser -vm "$mp" 2>&1 | awk 'NF >= 4 && $(NF - 2) ~ /^[0-9]+$/ {
        print "    " $NF " (pid " $(NF - 2) ")" ($NF == "nautilus" ? ": open another folder in its window that shows the stick (do not eject it there: that switches the stick off)" : "") }' >&2
    fi
  done <<<"$left"
  return 1
}

# --- desktop ----------------------------------------------------------------

fab_launch() {
  if command -v uwsm >/dev/null; then
    setsid uwsm app -- "$@" </dev/null >/dev/null 2>&1 &
  else
    setsid "$@" </dev/null >/dev/null 2>&1 &
  fi
}

fab_exec() {
  if command -v uwsm >/dev/null; then exec setsid uwsm app -- "$@" </dev/null >/dev/null 2>&1
  else exec setsid "$@" </dev/null >/dev/null 2>&1; fi
}

fab_in_terminal() {
  local args=()
  [[ -n $1 ]] && args+=(--app-id="$1")
  [[ -n $2 ]] && args+=(--title="$2")
  shift 2
  fab_exec foot "${args[@]}" --working-directory="$PWD" "$@"
}

fab_ipc() {
  local answer
  answer=$(fabric-ipc "$@") || return "$?"
  [[ -z $answer ]] || printf '%s\n' "${answer##*$'\n'}"
}

fab_hypr_reload() { timeout -k 1 5 hyprctl reload >/dev/null 2>&1 || true; }

fab_focused_monitor() { timeout -k 1 2 hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused) | .name'; }

# --- hardware ---------------------------------------------------------------

# NVIDIA by its own tool. AMD tells a separate GPU by its memory: one in the
# processor has at most 4 GB set aside. FABRIC_SYSFS: a stand-in for tests.
fab_gpu() {
  local d mib bytes kind=none
  if command -v nvidia-smi >/dev/null; then
    mib=$(timeout -k 1 10 nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -1)
    if [[ $mib =~ ^[0-9]+$ ]]; then awk -v m="$mib" 'BEGIN { printf "nvidia\t%.1f\n", m / 1024 }'; return; fi
  fi
  for d in "${FABRIC_SYSFS:-/sys}"/class/drm/card[0-9]*/device; do
    case $(cat "$d/vendor" 2>/dev/null) in
      0x1002)
        bytes=$(cat "$d/mem_info_vram_total" 2>/dev/null || echo 0)
        if ((bytes > 4 * 1024 ** 3)); then
          awk -v b="$bytes" 'BEGIN { printf "amd\t%.1f\n", b / 1024 ^ 3 }'; return
        fi
        kind=shared ;;
      0x8086) kind=shared ;;
    esac
  done
  printf '%s\t0\n' "$kind"
}

# --- help ---------------------------------------------------------------------

# fabric-… --help is answered here, before the command does anything: a file
# sourced without arguments sees the script's own. Other scripts (a user's
# plugin) keep whatever they do with it.
case ${0##*/}:${1:-} in
  fabric-hyprctl:*) ;;
  fabric-*:-h|fabric-*:--help) fab_usage 0 ;;
esac
