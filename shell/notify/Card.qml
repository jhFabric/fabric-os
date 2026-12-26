import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs
import qs.components

// One notification: icon, app and time, summary, body, action buttons.
// A click on the card runs its default action; a right or middle click, or ×,
// dismisses it. In a toast the timeout pauses while the pointer is on the card.
Rectangle {
  id: card

  required property var notification
  property bool toast: true
  readonly property var n: notification

  width: 360
  height: content.implicitHeight + 24
  color: Theme.background
  border.color: n.urgency === NotificationUrgency.Critical ? Theme.danger : Theme.panelBorder
  border.width: Theme.panelBorderWidth

  // A file path, an image the sender sent, or a theme icon name that exists
  // (iconPath with check returns "" for a missing one). image://icon/ URLs
  // are theme names too, so they go through the same check.
  function resolve(src) {
    if (!src) return ""
    if (src.startsWith("/")) return "file://" + src
    if (src.startsWith("image://icon/")) return Quickshell.iconPath(src.slice(13), true)
    if (src.startsWith("file://") || src.startsWith("image://")) return src
    return Quickshell.iconPath(src, true)
  }
  readonly property string iconSource: resolve(n.image) || resolve(n.appIcon)
    || resolve(n.desktopEntry) || ""

  function ago(d) {
    const m = Math.floor((Date.now() - d) / 60000)
    return m < 1 ? "now" : m < 60 ? m + " min" : Qt.formatTime(d, "HH:mm")
  }
  readonly property date arrived: new Date((Notifications.arrivedAt || {})[n.id] || Date.now())

  Timer {
    running: card.toast && Notifications.timeout(card.n) > 0 && !hover.hovered
    interval: Notifications.timeout(card.n)
    onTriggered: Notifications.hide(card.n)
  }

  HoverHandler { id: hover }

  // The sender may close or replace it first.
  Connections {
    target: card.n
    function onClosed() { Notifications.hide(card.n) }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: (e) => { if (e.button === Qt.LeftButton) Notifications.invoke(card.n); else Notifications.dismiss(card.n) }
  }

  Row {
    id: content
    x: 12; y: 12
    width: parent.width - 24
    spacing: 10

    Image {
      id: icon
      // Only an icon that actually loads takes room; a missing theme icon
      // would otherwise draw Qt's placeholder.
      readonly property bool usable: card.iconSource !== "" && status === Image.Ready
      visible: usable
      width: usable ? 36 : 0
      height: 36
      source: card.iconSource
      sourceSize.width: 72; sourceSize.height: 72
      fillMode: Image.PreserveAspectFit
      asynchronous: true
    }

    Column {
      width: parent.width - (icon.usable ? 46 : 0)
      spacing: 3

      Item {
        width: parent.width; height: 16
        Label {
          width: parent.width - 60
          text: card.n.appName || ""
          color: Theme.muted
          font.pixelSize: Theme.textXs
        }
        Label {
          anchors.right: close.left; anchors.rightMargin: 6
          text: card.ago(card.arrived)
          color: Theme.dim
          font.pixelSize: Theme.textXs
        }
        Text {
          id: close
          anchors.right: parent.right
          text: ""
          color: closeMouse.containsMouse ? Theme.accent : Theme.muted
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSize
          MouseArea { id: closeMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: Notifications.dismiss(card.n) }
        }
      }

      Label {
        width: parent.width
        text: card.n.summary
        font.pixelSize: 14
        font.bold: true
        wrapMode: Text.WordWrap
        maximumLineCount: 2
      }

      Text {
        width: parent.width
        visible: text !== ""
        text: card.n.body
        textFormat: Text.StyledText
        color: Theme.foreground
        linkColor: Theme.link
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        wrapMode: Text.Wrap
        maximumLineCount: card.toast ? 4 : 8
        elide: Text.ElideRight
        onLinkActivated: (url) => Qt.openUrlExternally(url)
      }

      Flow {
        visible: card.n.actions.filter(a => a.identifier !== "default").length > 0
        width: parent.width
        spacing: 6
        topPadding: 4
        Repeater {
          model: card.n.actions.filter(a => a.identifier !== "default")
          Button2 {
            required property var modelData
            text: modelData.text
            onClicked: { modelData.invoke(); if (!card.n.resident) Notifications.dismiss(card.n) }
          }
        }
      }
    }
  }
}
