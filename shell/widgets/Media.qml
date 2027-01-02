import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs
import qs.components

// The media widget: one button for the player that last started playing
// (Players.qml, which the media keys control too); hidden while no player
// runs. Left click: the panel with cover, track, a seek slider and the
// controls; a click on cover or title brings the source up (its window, or
// a streaming service's overlay). Other players show only while they play
// too, so paused browser tabs stay out. The player's own volume is left to
// the app; the system volume is the audio widget's. Right click: the chosen
// streaming service's overlay (play / pause without one). Middle click:
// play / pause. Wheel: next / previous track.
//
// Plugins add streaming services ("media" in plugin.json: a command, the
// services, the setting that picks one; the streaming plugin): the panel
// offers the chosen service as a small button beside the controls (a row
// while nothing plays), and the button shows even before anything plays,
// so the first click on the service starts it.
//
// bar.json: {"id": "media", "notify": false} turns the track notes off.
BarButton {
  id: root

  property bool notify: true
  onNotifyChanged: Players.notifyTracks = notify
  Component.onCompleted: Players.notifyTracks = notify

  readonly property var player: Players.player
  readonly property var all: Players.list
  readonly property var others: all.filter(p => p !== player && p.isPlaying)

  // The chosen service of every plugin with a "media" part.
  readonly property var services: {
    const reg = Plugins.registry, out = []
    for (const id of Object.keys(reg).sort()) {
      const m = reg[id].enabled && reg[id].media
      if (!m || !m.command || !(m.services || []).length) continue
      if (m.setting && !Features.available) continue
      const pick = m.setting ? Features.values[m.setting] : ""
      const s = m.services.find(x => x.id === pick) || m.services[0]
      out.push({ name: s.name, command: m.command + " " + s.id,
                 icon: s.icon ? "file://" + reg[id].dir + "/" + s.icon : "",
                 identity: (s.identity || s.name).toLowerCase() })
    }
    return out
  }
  function showSource() {
    const p = player, s = serviceOf(p)
    if (s) runClosed(s.command)
    else { Popups.close(); if (p && p.canRaise) p.raise() }
  }
  // Close the panel first and run the command a moment later: the panel's
  // focus grab is then gone before the overlay takes the focus (a grab
  // left behind would keep every window from clicks and keys).
  function runClosed(command) {
    Popups.close()
    later.command = command
    later.restart()
  }
  Timer { id: later; property string command: ""; interval: 150; onTriggered: Run.cmd(command) }
  // The service a player belongs to: its MPRIS identity or desktop entry
  // contains the service's "identity" (plain text, any case).
  function serviceOf(p) {
    if (!p) return null
    const names = ((p.identity || "") + "\n" + (p.desktopEntry || "")).toLowerCase()
    return services.find(s => names.includes(s.identity)) || null
  }

  visible: player !== null || services.length > 0
  // The icon theme's "fabric-media" when it has one (an own theme, e.g. a
  // turntable), else the Nerd Font music note. Same strength whether
  // something plays or not, like every other bar icon.
  icon: Quickshell.iconPath("fabric-media", true)
  text: Theme.glyph(0xF075A)
  tooltip: player ? [player.trackTitle, player.trackArtist].filter(s => s).join(" — ") || player.identity : ""
  active: popup.opened

  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    // Right: the chosen streaming service's overlay (as the button in the
    // panel), play / pause when there is none. Middle: play / pause.
    else if (button === Qt.RightButton && services.length) runClosed(services[0].command)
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
      Label { visible: root.player === null; text: "Nothing playing"; color: Theme.muted }

      // Cover and track. A click brings the source up: a streaming service's
      // overlay, else the player's window.
      Item {
        visible: root.player !== null
        width: parent.width
        height: track.height
        Row {
          id: track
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
              sourceSize: Qt.size(Math.round(72 * Screen.devicePixelRatio), Math.round(72 * Screen.devicePixelRatio))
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
            Label { width: parent.width; text: root.player ? (root.player.trackAlbum || "") : ""; color: Theme.muted; font.pixelSize: Theme.textXs }
          }
        }
        MouseArea {
          anchors.fill: parent
          enabled: root.player !== null && (root.serviceOf(root.player) !== null || root.player.canRaise)
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.showSource()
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
          Label { text: root.clock(root.player ? root.player.position : -1); color: Theme.muted; font.pixelSize: Theme.textXs }
          Label { anchors.right: parent.right; text: root.clock(root.player ? root.player.length : -1); color: Theme.muted; font.pixelSize: Theme.textXs }
        }
      }

      // Controls: previous, play / pause, next; at the right a small button
      // per streaming service that shows or hides its overlay.
      Item {
        visible: root.player !== null
        width: parent.width
        height: controls.height
        Row {
          id: controls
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
        Row {
          anchors.right: parent.right
          spacing: 6
          Repeater {
            model: root.services
            IconButton {
              required property var modelData
              glyph: Theme.glyph(0xF03CC)
              image: modelData.icon
              tooltip: modelData.name + ": show or hide"
              onClicked: root.runClosed(modelData.command)
            }
          }
        }
      }

      // Other players that are playing right now (paused browser tabs and
      // the like stay out); a click makes one the controlled player.
      Column {
        width: parent.width
        visible: root.others.length > 0
        Heading { text: "Also playing" }
        Repeater {
          model: root.others
          Row2 {
            required property var modelData
            icon: Theme.glyph(0xF040A)
            text: modelData.identity
            detail: modelData.trackTitle || ""
            onClicked: Players.select(modelData)
          }
        }
      }

      // Nothing playing: the streaming services as rows, started on the
      // first click.
      Repeater {
        model: root.player === null ? root.services : []
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF03CC)
          text: modelData.name
          detail: "Start it; log in and pick music there"
          onClicked: root.runClosed(modelData.command)
        }
      }
    }
  }
}
