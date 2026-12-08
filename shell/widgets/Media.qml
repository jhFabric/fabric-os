import QtQuick
import qs
import qs.components

// Previous / next / play-pause for the player that last started playing
// (Players.qml, the same one the media keys control). Hidden while no player
// is running.
Row {
  id: root

  readonly property var player: Players.player

  visible: player !== null

  // Nerd Font glyphs (Material Design): skip previous, skip next, play, pause.
  BarButton {
    text: Theme.glyph(0xF04AE)
    tooltip: "Previous"
    onClicked: Players.previous()
  }
  BarButton {
    text: Theme.glyph(0xF04AD)
    tooltip: "Next"
    onClicked: Players.next()
  }
  BarButton {
    text: root.player && root.player.isPlaying ? Theme.glyph(0xF03E4) : Theme.glyph(0xF040A)
    tooltip: root.player ? (root.player.trackTitle || root.player.identity) : ""
    onClicked: Players.playPause()
  }
}
