import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// Weather (medium): Open-Meteo, no account. Click the city to type another one (its name is looked up once, after
// that only the coordinates are sent); click the big temperature to switch C/F. Refreshes every 15 minutes.
DWCard {
    id: w
    plain: !vib
    readonly property string place: cv("place", "")
    readonly property real lat: cv("lat", 0)
    readonly property real lon: cv("lon", 0)
    readonly property bool hasPlace: place !== "" && (lat !== 0 || lon !== 0)
    readonly property bool fahrenheit: cv("units", "c") === "f"
    property var fc: null
    property string status: ""

    function deg(t) { return Math.round(t) + "°"; }
    function describe(c) {
        if (c === 0) return "Clear"; if (c === 1) return "Mostly Clear"; if (c === 2) return "Partly Cloudy"; if (c === 3) return "Cloudy";
        if (c === 45 || c === 48) return "Fog"; if (c >= 51 && c <= 57) return "Drizzle"; if (c >= 61 && c <= 67) return "Rain";
        if (c >= 71 && c <= 77) return "Snow"; if (c >= 80 && c <= 82) return "Showers"; if (c === 85 || c === 86) return "Snow Showers";
        if (c >= 95) return "Thunderstorms"; return "—";
    }
    function hourLabel(d) { const h = d.getHours(); return ((h % 12) || 12) + (h < 12 ? "AM" : "PM"); }

    Process {
        id: fetch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text), cur = j.current, h = j.hourly;
                    const ct = cur.time.slice(0, 13);
                    let start = 0;
                    for (let i = 0; i < h.time.length; i++) if (h.time[i].slice(0, 13) >= ct) { start = i; break; }
                    const hours = [];
                    for (let i = start; i < Math.min(h.time.length, start + 6); i++)
                        hours.push({ t: new Date(+h.time[i].slice(0, 4), +h.time[i].slice(5, 7) - 1, +h.time[i].slice(8, 10), +h.time[i].slice(11, 13)), temp: h.temperature_2m[i], code: h.weather_code[i], day: h.is_day[i] === 1 });
                    w.fc = { temp: cur.temperature_2m, code: cur.weather_code, day: cur.is_day === 1, hi: j.daily.temperature_2m_max[0], lo: j.daily.temperature_2m_min[0], hours: hours };
                    w.status = "";
                } catch (e) { w.status = "No forecast"; }
            }
        }
    }
    function refresh() {
        if (!hasPlace) return;
        fetch.command = ["curl", "-s", "--max-time", "20",
            "https://api.open-meteo.com/v1/forecast?latitude=" + lat + "&longitude=" + lon
            + "&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min"
            + "&timezone=auto&forecast_days=2&temperature_unit=" + (fahrenheit ? "fahrenheit" : "celsius")];
        fetch.running = true;
    }
    Process {
        id: geo
        property string query: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (!j.results || !j.results.length) { w.status = "Couldn't find " + geo.query; return; }
                    const r = j.results[0];
                    w.saveCfg("place", r.name); w.saveCfg("lat", r.latitude); w.saveCfg("lon", r.longitude);
                    w.status = ""; w.fc = null;
                } catch (e) { w.status = "Offline"; }
            }
        }
    }
    function lookup(q) {
        q = q.trim(); if (q === "") return;
        geo.query = q; w.status = "Looking up " + q + "…";
        geo.command = ["curl", "-s", "--max-time", "20", "https://geocoding-api.open-meteo.com/v1/search?count=1&language=en&format=json&name=" + encodeURIComponent(q)];
        geo.running = true;
    }
    onHasPlaceChanged: { fc = null; refresh(); }
    onLatChanged: { fc = null; refresh(); }
    onLonChanged: refresh()
    onFahrenheitChanged: refresh()
    Component.onCompleted: refresh()
    Timer { interval: 900000; running: w.hasPlace; repeat: true; onTriggered: w.refresh() }

    readonly property bool day: fc === null || fc.day
    // sky (Vibrant keeps the frosted card instead)
    Rectangle {
        anchors.fill: parent; radius: 22; visible: !w.vib
        gradient: Gradient {
            GradientStop { position: 0; color: w.day ? "#3d8ce0" : "#23305c" }
            GradientStop { position: 1; color: w.day ? "#2a6cc4" : "#0f1733" }
        }
    }

    // nothing yet
    Item {
        visible: w.fc === null
        anchors.fill: parent
        DWText { x: 16; y: 62; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; kind: "semibold"; font.pixelSize: 15; color: "white"
                 text: w.hasPlace ? (w.status !== "" ? w.status : "Loading weather…") : "Set your city" }
        DWText { x: 16; y: 86; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.78)
                 text: w.hasPlace ? w.place : (w.status !== "" ? w.status : "Click to choose where to show the weather for") }
        MouseArea { anchors.fill: parent; visible: !w.hasPlace; cursorShape: Qt.PointingHandCursor; onClicked: city.open("") }
    }

    Item {
        visible: w.fc !== null
        anchors.fill: parent
        readonly property color soft: Qt.rgba(1, 1, 1, 0.78)
        DWText { x: 16; y: 14; width: w.width * 0.55; kind: "semibold"; font.pixelSize: 15; color: "white"; text: w.place + (w.status !== "" ? "  ·  " + w.status : "") }
        DWText { x: 14; y: 30; width: w.width * 0.5; kind: "light"; font.pixelSize: 40; color: "white"; text: w.fc ? w.deg(w.fc.temp) : "" }
        DWWeatherIcon { x: w.width - 16 - 11 - 11; y: 14 + 9 - 11; s: 22; code: w.fc ? w.fc.code : 0; isDay: w.fc ? w.fc.day : true }
        DWText { x: w.width - 16 - w.width * 0.45; y: 40; width: w.width * 0.45; horizontalAlignment: Text.AlignRight; kind: "semibold"; font.pixelSize: 13; color: "white"; text: w.fc ? w.describe(w.fc.code) : "" }
        DWText { x: w.width - 16 - w.width * 0.45; y: 58; width: w.width * 0.45; horizontalAlignment: Text.AlignRight; font.pixelSize: 13; color: parent.soft
                 text: w.fc ? "H:" + w.deg(w.fc.hi) + " L:" + w.deg(w.fc.lo) : "" }
        Repeater {
            model: w.fc ? w.fc.hours : []
            delegate: Item {
                required property var modelData
                required property int index
                readonly property real colW: (w.width - 32) / 6
                x: 16 + colW * index; width: colW; height: w.height
                DWText { y: 100; width: parent.width; horizontalAlignment: Text.AlignHCenter; kind: "semibold"; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.78); text: index === 0 ? "Now" : w.hourLabel(modelData.t) }
                DWWeatherIcon { x: parent.width / 2 - 9; y: 126 - 9; s: 18; code: index === 0 ? w.fc.code : modelData.code; isDay: index === 0 ? w.fc.day : modelData.day }
                DWText { y: 140; width: parent.width; horizontalAlignment: Text.AlignHCenter; kind: "semibold"; font.pixelSize: 13; color: "white"; text: w.deg(index === 0 ? w.fc.temp : modelData.temp) }
            }
        }
        MouseArea { x: 16; y: 12; width: w.width * 0.5; height: 22; cursorShape: Qt.PointingHandCursor; onClicked: city.open(w.place) }                // the city
        MouseArea { x: 14; y: 30; width: 110; height: 52; cursorShape: Qt.PointingHandCursor; onClicked: w.saveCfg("units", w.fahrenheit ? "c" : "f") }   // the temperature: C/F
    }
    DWInput { id: city; card: w; x: 16; y: 62; width: w.width - 32; placeholder: "Type a city and press Enter"; onSubmitted: t => w.lookup(t); z: 2 }
}
