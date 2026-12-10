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
// changed it: the song ending, a media key, the panel, the app itself,
// unless the player's window is in view (bin/fabric-media-note). The
// previous track's note is closed once the new one is out (not replaced: a
// replaced note whose card has timed out would stay off screen), and the
// note carries the cover. Off with {"id": "media", "notify": false} in
// bar.json.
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
    note.command = ["fabric-media-note", p.trackArtUrl || "", p.trackTitle,
                    p.trackArtist || "", p.identity || "Media", p.dbusName]
    note.running = true
  }

  // bin/fabric-media-note: stays quiet while the player's window is in
  // view, fetches the cover, prints the new note's id.
  Process {
    id: note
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
