import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// The weather as an icon beside the clock; a click shows the temperature,
// today and the next days.
//
// Data: Open-Meteo (no key). The place comes from ~/.config/fabric/weather.json,
//   { "place": "Berlin" }                      looked up by name, or
//   { "place": "Home", "latitude": 52.5, "longitude": 13.4 }
// Without the file the widget stays hidden.
BarButton {
  id: root

  readonly property string configPath: Quickshell.env("HOME") + "/.config/fabric/weather.json"
  property var place: null          // { name, latitude, longitude }
  property var wx: null             // Open-Meteo forecast ("data" is taken by Item)
  property string problem: ""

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
    path: root.configPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoadFailed: root.place = null
    onLoaded: {
      let c
      try { c = JSON.parse(text()) } catch (e) { root.problem = "weather.json is not valid JSON"; return }
      if (c.latitude !== undefined && c.longitude !== undefined) {
        root.place = { name: c.place || "", latitude: c.latitude, longitude: c.longitude }
        root.refresh()
      } else if (c.place) {
        geo.command = ["curl", "-fsS", "--max-time", "10",
          "https://geocoding-api.open-meteo.com/v1/search?count=1&format=json&name=" + encodeURIComponent(c.place)]
        geo.running = true
      }
    }
  }

  Process {
    id: geo
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const r = JSON.parse(text).results[0]
          root.place = { name: r.name, latitude: r.latitude, longitude: r.longitude }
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
    }
  }
}
