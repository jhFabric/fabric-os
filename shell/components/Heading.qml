import QtQuick
import qs

// A section label in a panel: small, muted, spaced capitals.
Text {
  color: Theme.muted
  font.family: Theme.fontFamily
  font.pixelSize: Theme.textXs
  font.capitalization: Font.AllUppercase
  font.letterSpacing: 1
  topPadding: 4
  bottomPadding: 2
}
