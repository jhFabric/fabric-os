import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs
import qs.components

// The media widget: one button for the player that last started playing
// (Players.qml, which the media keys control too); hidden while no player
// runs. Left click: the panel with cover, track, a seek slider, the
// controls, the player's volume, the running players to choose from and a
// row that brings the player's window up. Right or middle click: play /
// pause. Wheel: next / previous track.
//
// bar.json: {"id": "media", "notify": false} turns the track notes off.
BarButton {
  id: root

  property bool notify: true
  onNotifyChanged: Players.notifyTracks = notify
  Component.onCompleted: Players.notifyTracks = notify

  readonly property var player: Players.player
  readonly property var all: Mpris.players.values

  visible: player !== null
  // Nerd Font (Material Design): music note; dim while paused.
  text: Theme.glyph(0xF075A)
  textColor: player && player.isPlaying ? Theme.foreground : Theme.muted
  tooltip: player ? [player.trackTitle, player.trackArtist].filter(s => s).join(" — ") || player.identity : ""
  active: popup.opened

  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else Players.playPause()
  }
  // A touchpad sends many small steps: one track per 400 ms at most.
  property double lastSkip: 0
  onScrolled: (steps) => {
    const now = Date.now()
    if (now - lastSkip < 400) return
    lastSkip = now
    if (steps > 0) Players.next(); else Players.previous()
  }

  function clock(s) {
    if (!(s >= 0)) return "–:––"
    s = Math.floor(s)
    const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = s % 60
    const mm = h > 0 ? String(m).padStart(2, "0") : String(m)
    return (h > 0 ? h + ":" : "") + mm + ":" + String(sec).padStart(2, "0")
  }

  Popup {
    id: popup
    owner: root
    name: "media"
    contentWidth: 320

    // MPRIS does not push the position: read it again every second while
    // the panel shows it.
    Timer {
      interval: 1000; repeat: true; triggeredOnStart: true
      running: popup.opened && root.player !== null && root.player.isPlaying
      onTriggered: if (root.player) root.player.positionChanged()
    }

    Column {
      width: parent.width
      spacing: 8

      Heading { text: root.player ? root.player.identity : "Media" }

      // Cover and track
      Row {
        width: parent.width
        spacing: 12
        Rectangle {
          width: 72; height: 72
          color: Theme.surface
          Image {
            id: cover
            anchors.fill: parent
            source: root.player ? root.player.trackArtUrl : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
          }
          Text {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            text: Theme.glyph(0xF075A)
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: 28
          }
        }
        Column {
          width: parent.width - 84
          anchors.verticalCenter: parent.verticalCenter
          spacing: 2
          Label { width: parent.width; text: root.player ? (root.player.trackTitle || "Nothing playing") : ""; font.pixelSize: 14 }
          Label { width: parent.width; text: root.player ? (root.player.trackArtist || "") : ""; color: Theme.muted }
          Label { width: parent.width; text: root.player ? (root.player.trackAlbum || "") : ""; color: Theme.muted; font.pixelSize: 11 }
        }
      }

      // Seek
      Column {
        width: parent.width
        spacing: 2
        visible: root.player !== null && root.player.lengthSupported && root.player.length > 0
        Slider {
          width: parent.width
          value: root.player && root.player.length > 0 ? root.player.position / root.player.length : 0
          onMoved: (v) => { if (root.player && root.player.canSeek) root.player.position = v * root.player.length }
        }
        Item {
          width: parent.width; height: 14
          Label { text: root.clock(root.player ? root.player.position : -1); color: Theme.muted; font.pixelSize: 11 }
          Label { anchors.right: parent.right; text: root.clock(root.player ? root.player.length : -1); color: Theme.muted; font.pixelSize: 11 }
        }
      }

      // Controls: previous, play / pause, next
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10
        IconButton { glyph: Theme.glyph(0xF04AE); tooltip: "Previous"; opacity: root.player && root.player.canGoPrevious ? 1 : 0.4; onClicked: Players.previous() }
        IconButton {
          width: 44
          glyph: root.player && root.player.isPlaying ? Theme.glyph(0xF03E4) : Theme.glyph(0xF040A)
          tooltip: root.player && root.player.isPlaying ? "Pause" : "Play"
          onClicked: Players.playPause()
        }
        IconButton { glyph: Theme.glyph(0xF04AD); tooltip: "Next"; opacity: root.player && root.player.canGoNext ? 1 : 0.4; onClicked: Players.next() }
      }

      // The player's own volume
      Row {
        width: parent.width
        spacing: 8
        visible: root.player !== null && root.player.volumeSupported
        Text {
          anchors.verticalCenter: parent.verticalCenter
          width: 18
          text: Theme.glyph(0xF057E)
          color: Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: 14
        }
        Slider {
          width: parent.width - 26
          anchors.verticalCenter: parent.verticalCenter
          value: root.player ? root.player.volume : 0
          onMoved: (v) => { if (root.player) root.player.volume = v }
        }
      }

      // The running players, when there is a choice
      Column {
        width: parent.width
        visible: root.all.length > 1
        Heading { text: "Players" }
        Repeater {
          model: root.all
          Row2 {
            required property var modelData
            icon: modelData.isPlaying ? Theme.glyph(0xF040A) : Theme.glyph(0xF03E4)
            text: modelData.identity
            detail: modelData.trackTitle || ""
            active: modelData === root.player
            onClicked: Players.select(modelData)
          }
        }
      }

      Row2 {
        visible: root.player !== null && root.player.canRaise
        icon: Theme.glyph(0xF03CC)
        text: "Open " + (root.player ? root.player.identity : "")
        onClicked: { const p = root.player; Popups.close(); p.raise() }
      }
    }
  }
}
