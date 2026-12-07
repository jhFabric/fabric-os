import QtQuick
import Quickshell.Services.Mpris
import qs
import qs.components

// Previous / next / play-pause for the player that is playing, or else the
// first one that can be controlled. Hidden while no player is running.
Row {
  id: root

  readonly property var player: {
    const list = Mpris.players.values
    for (let i = 0; i < list.length; i++) if (list[i].isPlaying) return list[i]
    for (let i = 0; i < list.length; i++) if (list[i].canControl) return list[i]
    return null
  }

  visible: player !== null

  // Nerd Font glyphs (Material Design): skip previous, skip next, play, pause.
  BarButton {
    text: "\u{F04AE}"
    tooltip: "Previous"
    onClicked: if (root.player && root.player.canGoPrevious) root.player.previous()
  }
  BarButton {
    text: "\u{F04AD}"
    tooltip: "Next"
    onClicked: if (root.player && root.player.canGoNext) root.player.next()
  }
  BarButton {
    text: root.player && root.player.isPlaying ? "\u{F03E4}" : "\u{F040A}"
    tooltip: root.player ? (root.player.trackTitle || root.player.identity) : ""
    onClicked: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
  }
}
