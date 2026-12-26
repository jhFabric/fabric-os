import QtQuick
import Quickshell.Io

// A program whose output is read once it has ended: output(text) carries all
// of stdout. refresh() starts it; asked again during a run, it runs once more
// afterwards, so a change in between is not missed.
Process {
  id: command

  signal output(string text)
  property bool pending: false

  function refresh() {
    if (running) pending = true
    else running = true
  }

  // The tab-separated fields of each line that is not empty.
  function rows(text) { return text.split("\n").filter(l => l !== "").map(l => l.split("\t")) }

  stdout: StdioCollector { onStreamFinished: command.output(text) }
  onExited: if (pending) { pending = false; Qt.callLater(refresh) }
}
