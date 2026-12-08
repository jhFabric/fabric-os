pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The one media player the bar's buttons and the media keys act on: the one
// that last started playing (Jonas, 2026-12-08) — pausing it keeps it the
// target, so play resumes the same app, and another app takes over only by
// starting to play itself. Until anything has played, the one playing now,
// else the first that can be controlled.
Singleton {
  id: players

  // Bus name of the player that last went from not playing to playing.
  property string lastStarted: ""

  readonly property var player: {
    const list = Mpris.players.values
    return list.find(p => p.dbusName === lastStarted)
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

  function playPause() { if (player && player.canTogglePlaying) player.togglePlaying() }
  function next() { if (player && player.canGoNext) player.next() }
  function previous() { if (player && player.canGoPrevious) player.previous() }
}
