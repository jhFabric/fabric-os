pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The optional parts of the desktop, as chosen in a plugin's menu under Menu › Setup › Plugins
// (bin/fabric-feature writes ~/.config/fabric/features.json; the shell
// follows the file live). Which settings exist and their defaults are the
// plugins' business ("settings" in plugin.json): `values` holds the file as
// it is, and a plugin reads its own key with its own default.
Singleton {
  id: features

  readonly property bool available: source.value !== null
  readonly property var values: source.value || ({})

  JsonFile {
    id: source
    domain: "features"
  }
}
