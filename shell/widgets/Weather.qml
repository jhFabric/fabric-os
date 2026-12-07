import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// The weather as an icon beside the clock; a click shows the temperature,
// today and the next days.
//
// Data: Open-Meteo (no key). Places come from ~/.config/fabric/weather.json:
//   { "places": [ { "name": "Aachen (52074)", "latitude": 50.77664, "longitude": 6.08342, "country": "de" },
//                 { "name": "Berlin" } ],
//     "shown": 0 }
// A place without coordinates is looked up by name. The bar shows place
// `shown`. The panel's Places section switches between places, removes them
// (×, not the last one) and adds new ones: type a town or a postcode, Enter
// searches (`fabric-geocode`, OpenStreetMap; postcodes in the countries of
// the places already listed first), a click on a match adds it with its
// coordinates and country. Every change is written back to the file. Without the file
// the widget stays hidden.
BarButton {
  id: root

  readonly property string configPath: Quickshell.env("HOME") + "/.config/fabric/weather.json"
  property var places: []           // from weather.json
  property int shownIndex: 0
  property var place: null          // { name, latitude, longitude } being shown
  property var wx: null             // Open-Meteo forecast ("data" is taken by Item)
  property string problem: ""
  property var found: []            // geocoding matches for the Add field
  property string query: ""         // what was searched
  property string searchProblem: ""

  visible: place !== null
  // Only the icon, as on helios; the temperature is in the panel and the tooltip.
  text: wx ? glyphFor(wx.current.weather_code, wx.current.is_day) : "\uF0C2"
  tooltip: wx ? Math.round(wx.current.temperature_2m) + "° " + words(wx.current.weather_code) : ""
  active: popup.opened
  onClicked: (button) => { if (button === Qt.LeftButton) popup.toggle(); else refresh() }

  // WMO weather codes -> Nerd Font glyph and words.
  function glyphFor(code, isDay) {
    if (code === 0) return isDay ? Theme.glyph(0xF0599) : Theme.glyph(0xF0594)        // sunny / night
    if (code <= 2) return isDay ? Theme.glyph(0xF0595) : Theme.glyph(0xF0F31)         // partly cloudy
    if (code === 3) return Theme.glyph(0xF0590)                                       // cloudy
    if (code <= 48) return Theme.glyph(0xF0591)                                       // fog
    if (code <= 57) return Theme.glyph(0xF0597)                                       // drizzle
    if (code <= 67 || (code >= 80 && code <= 82)) return Theme.glyph(0xF0596)         // rain
    if (code <= 77 || code === 85 || code === 86) return Theme.glyph(0xF0598)         // snow
    return Theme.glyph(0xF0593)                                                       // thunder
  }
  function words(code) {
    const t = { 0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast", 45: "Fog", 48: "Rime fog",
      51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle", 56: "Freezing drizzle", 57: "Freezing drizzle",
      61: "Light rain", 63: "Rain", 65: "Heavy rain", 66: "Freezing rain", 67: "Freezing rain",
      71: "Light snow", 73: "Snow", 75: "Heavy snow", 77: "Snow grains", 80: "Showers", 81: "Showers",
      82: "Heavy showers", 85: "Snow showers", 86: "Snow showers", 95: "Thunderstorm", 96: "Thunderstorm, hail",
      99: "Thunderstorm, hail" }
    return t[code] || ""
  }

  FileView {
    id: config
    path: root.configPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoadFailed: { root.places = []; root.place = null }
    onLoaded: {
      let c
      try { c = JSON.parse(text()) } catch (e) { root.problem = "weather.json is not valid JSON"; return }
      const places = (c.places || []).filter(p => p && p.name)
      const shown = Math.max(0, Math.min(places.length - 1, c.shown || 0))
      // Our own save comes back as a change: nothing to do then.
      if (root.place && shown === root.shownIndex && JSON.stringify(places) === JSON.stringify(root.places)) return
      root.places = places
      root.show(shown)
    }
  }

  function save() {
    config.setText(JSON.stringify({ places: places, shown: shownIndex }, null, 2) + "\n")
  }

  function choose(i) {
    if (i === shownIndex) return
    show(i)
    save()
  }

  function remove(i) {
    if (places.length < 2) return
    const p = places.slice()
    p.splice(i, 1)
    places = p
    if (i < shownIndex) shownIndex--
    else if (i === shownIndex) show(Math.min(i, p.length - 1))
    save()
  }

  function search(text) {
    const q = text.trim()
    found = []; searchProblem = ""; query = q
    if (q.length < 2) return
    const countries = [...new Set(places.map(p => p.country).filter(c => c))].join(",")
    geoSearch.command = ["fabric-geocode", q, countries]
    geoSearch.running = true
  }

  // fabric-geocode already names a postcode match "Aachen (52074)".
  function add(r) {
    let i = places.findIndex(p => p.name === r.name)
    if (i < 0) {
      places = places.concat([{ name: r.name, latitude: r.latitude, longitude: r.longitude, country: r.country }])
      i = places.length - 1
    }
    found = []; query = ""; addField.text = ""
    show(i)
    save()
  }

  Process {
    id: geoSearch
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.found = JSON.parse(text)
          root.searchProblem = root.found.length ? "" : "Nothing found for “" + root.query + "”"
        } catch (e) { root.searchProblem = "Search unavailable" }
      }
    }
  }

  function show(i) {
    const p = places[i]
    if (!p) { place = null; return }
    shownIndex = i
    wx = null
    if (p.latitude !== undefined && p.longitude !== undefined) {
      place = { name: p.name, latitude: p.latitude, longitude: p.longitude }
      refresh()
    } else {
      geo.command = ["curl", "-fsS", "--max-time", "10",
        "https://geocoding-api.open-meteo.com/v1/search?count=1&format=json&name=" + encodeURIComponent(p.name)]
      geo.running = true
    }
  }

  Process {
    id: geo
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const r = JSON.parse(text).results[0]
          root.place = { name: root.places[root.shownIndex].name, latitude: r.latitude, longitude: r.longitude }
          root.refresh()
        } catch (e) { root.problem = "Place not found" }
      }
    }
  }

  function refresh() {
    if (!place || forecast.running) return
    forecast.command = ["curl", "-fsS", "--max-time", "15",
      "https://api.open-meteo.com/v1/forecast?latitude=" + place.latitude + "&longitude=" + place.longitude
      + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
      + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset"
      + "&timezone=auto&forecast_days=6"]
    forecast.running = true
  }

  Process {
    id: forecast
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.wx = JSON.parse(text); root.problem = "" } catch (e) { root.problem = "Weather unavailable" }
      }
    }
  }

  Timer { interval: 15 * 60 * 1000; running: root.place !== null; repeat: true; onTriggered: root.refresh() }

  Popup {
    id: popup
    owner: root
    name: "weather"
    contentWidth: 260
    onAboutToOpen: root.refresh()

    Column {
      width: parent.width
      spacing: 4

      Heading { text: root.place ? root.place.name : "" }
      Label { visible: root.problem !== ""; text: root.problem; color: Theme.muted }

      Row {
        visible: root.wx !== null
        spacing: 12
        Label {
          text: root.wx ? root.glyphFor(root.wx.current.weather_code, root.wx.current.is_day) : ""
          font.pixelSize: 34
        }
        Column {
          anchors.verticalCenter: parent.verticalCenter
          Label { text: root.wx ? Math.round(root.wx.current.temperature_2m) + "°  " + root.words(root.wx.current.weather_code) : ""; font.pixelSize: 16 }
          Label {
            text: root.wx ? "feels " + Math.round(root.wx.current.apparent_temperature) + "° · "
                  + root.wx.current.relative_humidity_2m + "% · " + Math.round(root.wx.current.wind_speed_10m) + " km/h" : ""
            color: Theme.muted; font.pixelSize: 11
          }
        }
      }

      Label {
        visible: root.wx !== null
        text: root.wx ? "Sunrise " + root.wx.daily.sunrise[0].slice(11) + " · sunset " + root.wx.daily.sunset[0].slice(11) : ""
        color: Theme.muted; font.pixelSize: 11
      }

      Rectangle { width: parent.width; height: 1; color: Theme.base02; visible: root.wx !== null }

      Repeater {
        model: root.wx ? root.wx.daily.time.length : 0
        Row2 {
          required property int index
          readonly property var d: root.wx.daily
          icon: root.glyphFor(d.weather_code[index], 1)
          text: index === 0 ? "Today" : Qt.formatDate(new Date(d.time[index] + "T00:00"), "dddd")
          value: Math.round(d.temperature_2m_min[index]) + "° / " + Math.round(d.temperature_2m_max[index]) + "°"
               + (d.precipitation_probability_max[index] > 20 ? "  " + d.precipitation_probability_max[index] + "%" : "")
          height: 28
        }
      }

      Rectangle { width: parent.width; height: 1; color: Theme.base02 }
      Heading { text: "Places" }

      Repeater {
        model: root.places
        Row2 {
          id: placeRow
          required property var modelData
          required property int index
          height: 28
          icon: "\uF041"
          text: modelData.name
          active: index === root.shownIndex
          onClicked: root.choose(index)

          // Remove; never the last place, or the widget would be gone.
          Text {
            visible: root.places.length > 1
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            text: "\uF00D"
            color: removeMouse.containsMouse ? Theme.base08 : Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: 13
            MouseArea {
              id: removeMouse
              anchors { fill: parent; margins: -6 }
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.remove(placeRow.index)
            }
          }
        }
      }

      // Add a place: a town or a postcode, Enter searches.
      Rectangle {
        width: parent.width
        height: 30
        color: Theme.surface
        border.width: 1
        border.color: addField.activeFocus ? Theme.accent : Theme.base02
        radius: 4

        Label {
          anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
          visible: addField.text === ""
          text: "Add a town or postcode…"
          color: Theme.muted
        }
        TextInput {
          id: addField
          anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
          color: Theme.foreground
          selectionColor: Theme.base02
          font.family: Theme.fontFamily
          font.pixelSize: 13
          clip: true
          onAccepted: root.search(text)
          Keys.onEscapePressed: (event) => {
            // Escape clears the field first; on an empty field it closes the
            // panel (the bar's own Escape does not reach a focused field).
            if (text !== "" || root.found.length) { text = ""; root.found = []; root.searchProblem = "" }
            else Popups.close()
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.IBeamCursor
          onPressed: (e) => { addField.forceActiveFocus(); e.accepted = false }
        }
      }

      Label { visible: root.searchProblem !== ""; text: root.searchProblem; color: Theme.muted }
      Repeater {
        model: root.found
        Row2 {
          required property var modelData
          icon: "\uF067"
          text: modelData.name
          detail: modelData.detail
          onClicked: root.add(modelData)
        }
      }
    }
  }
}
