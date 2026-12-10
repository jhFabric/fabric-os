pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.notify

// The one media player the media widget and the media keys act on: the one
// that last started playing — pausing it keeps it the target, so play
// resumes the same app, and another app takes over only by starting to play
// itself or by being chosen in the media panel. Until anything has played,
// the one playing now, else the first that can be controlled.
//
// A new track of that player is announced in a notification, whatever
// changed it: the song ending, a media key, the panel, the app itself. The
// previous track's note is closed first (not replaced: a replaced note whose
// card has timed out would stay off screen), and the note carries the cover. Off with
// {"id": "media", "notify": false} in bar.json.
Singleton {
  id: players

  // Bus name of the player that last went from not playing to playing.
  property string lastStarted: ""
  property bool notifyTracks: true

  // The players, each once. An Electron app with its own MPRIS service
  // (tidal-hifi) also shows up through Chromium's media session
  // (org.mpris.MediaPlayer2.chromium.instance<pid>) with the same track; a
  // browser-session player (".instance") showing the same title and artist
  // as another player is that twin and is left out. The app's own service
  // is the richer one: it can raise its window and has the cover as a link.
  function same(a, b) {
    return a !== b && a.trackTitle !== "" && a.trackTitle === b.trackTitle
      && (a.trackArtist || "") === (b.trackArtist || "")
  }
  function twin(p) {
    return /\.instance[_0-9]/.test(p.dbusName)
      ? Mpris.players.values.find(o => !/\.instance[_0-9]/.test(o.dbusName) && same(p, o)) || null
      : null
  }
  readonly property var list: Mpris.players.values.filter(p => twin(p) === null)

  readonly property var player: {
    const started = Mpris.players.values.find(p => p.dbusName === lastStarted)
    const chosen = started ? twin(started) || started : null
    return (chosen && list.includes(chosen) ? chosen : null)
      || list.find(p => p.isPlaying)
      || list.find(p => p.canControl)
      || null
  }

  Instantiator {
    model: Mpris.players

    Connections {
      required property var modelData
      target: modelData
      function onIsPlayingChanged() { if (modelData.isPlaying) players.lastStarted = modelData.dbusName }
      Component.onCompleted: if (modelData.isPlaying && players.lastStarted === "") players.lastStarted = modelData.dbusName
    }
  }

  function select(p) { if (p) lastStarted = p.dbusName }
  function playPause() { if (player && player.canTogglePlaying) player.togglePlaying() }
  function next() { if (player && player.canGoNext) player.next() }
  function previous() { if (player && player.canGoPrevious) player.previous() }

  // ------------------------------------------------------------ track notes

  // Title and artist arrive one after the other; the note waits until they
  // have settled. What already plays when the shell starts is not announced.
  // The key is the track alone, not the player: an app and its browser
  // session twin (see `list`) change title a moment apart, the chosen
  // player flips between them meanwhile, and a key with the bus name in it
  // counted that as two changes (two notes per TIDAL track).
  readonly property string trackKey: player && player.trackTitle
    ? player.trackTitle + "\n" + (player.trackArtist || "") : ""
  property string announced: ""
  property bool primed: false
  property string noteId: ""

  onTrackKeyChanged: settle.restart()
  Timer { id: settle; interval: 700; onTriggered: players.announce() }
  Timer { interval: 3000; running: true; onTriggered: { players.primed = true; players.announced = players.trackKey } }

  function announce() {
    const p = player
    if (!primed || trackKey === "" || trackKey === announced) return
    announced = trackKey
    if (!notifyTracks || !p.isPlaying) return
    note.command = ["bash", "-c", note.script, "fabric-media",
                    p.trackArtUrl || "", p.trackTitle, p.trackArtist || "", p.identity || "Media",
                    p.dbusName]
    note.running = true
  }

  Process {
    id: note
    // No note while the player's window can be seen: a video hovered or
    // played in the browser in front of you needs none. The player's bus
    // name gives its process; it, or a parent up the tree, owns windows
    // (Hyprland knows each window's pid); a note is sent only when none of
    // them is on a workspace shown on a monitor, the special workspace
    // included. A player without a window (spotifyd, mpd) always notes.
    //
    // The cover: a local file as it is, a web URL fetched into the runtime
    // folder (a new name each time, so no image cache shows the old one).
    readonly property string script: '
      art=$1 title=$2 artist=$3 app=$4 bus=$5 img=""
      pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s "$bus" 2>/dev/null | cut -d " " -f 2)
      pids=()
      for _ in 1 2 3 4 5; do
        [[ $pid =~ ^[0-9]+$ && $pid -gt 1 ]] || break
        pids+=("$pid"); pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d " ")
      done
      if ((${#pids[@]})); then
        shown=$(hyprctl monitors -j | jq -c "[.[] | .activeWorkspace.name, .specialWorkspace.name | select(length > 0)]")
        list=$(IFS=,; echo "${pids[*]}")
        hyprctl clients -j | jq -e --argjson pids "[$list]" --argjson shown "$shown" "any(.[]; (.pid as \\$p | \\$pids | index(\\$p)) and (.workspace.name as \\$w | \\$shown | index(\\$w)))" >/dev/null && exit 0
      fi
      dir=${XDG_RUNTIME_DIR:-/tmp}
      rm -f "$dir"/fabric-media-art-*
      case $art in
        file://*) img=${art#file://}; img=$(printf "%b" "${img//%/\\\\x}") ;;
        http://*|https://*) f=$dir/fabric-media-art-$(date +%s%N); curl -sfL -m 3 -o "$f" "$art" && img=$f ;;
      esac
      args=(-a "$app" -u low -t 5000 -p)
      [[ -n $img && -f $img ]] && args+=(-i "$img")
      notify-send "${args[@]}" -- "$title" "$artist"'
    // The previous note goes once the new one is out (a note replaced in
    // place would not show again after it timed out).
    stdout: StdioCollector {
      onStreamFinished: {
        const id = text.trim()
        if (!/^[0-9]+$/.test(id)) return
        const old = Notifications.history.find(n => String(n.id) === players.noteId)
        if (old) Notifications.dismiss(old)
        players.noteId = id
      }
    }
  }
}
