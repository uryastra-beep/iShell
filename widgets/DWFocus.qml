import QtQuick
import Quickshell
import "../"

// Focus Timer (small): ring, start/pause, reset. Keeps running across restarts (the end time is saved).
// Click "Focus" to cycle the length (15 / 25 / 45 / 60 min) while it is not running.
DWCard {
    id: w
    readonly property var lengths: [15, 25, 45, 60]
    readonly property int length: cv("length", 25)
    readonly property real ends: cv("ends", 0)            // epoch ms; 0 = not running
    readonly property int savedLeft: cv("left", -1)       // seconds, while paused
    property real tick: Date.now()
    readonly property bool running: ends > 0
    readonly property int total: length * 60
    readonly property int left: running ? Math.max(0, Math.ceil((ends - tick) / 1000)) : (savedLeft >= 0 ? savedLeft : total)
    readonly property string phase: left === 0 ? "Done" : running ? "Running" : left === total ? "Ready" : "Paused"

    Timer { interval: 200; repeat: true; running: w.running; onTriggered: { w.tick = Date.now(); if (w.left === 0) w.finish(); } }
    function start() { const l = left === 0 ? total : left; saveCfg("left", -1); saveCfg("ends", Date.now() + l * 1000); tick = Date.now(); }
    function pause() { const l = left; saveCfg("ends", 0); saveCfg("left", l); }
    function reset() { saveCfg("ends", 0); saveCfg("left", -1); }
    function finish() { saveCfg("ends", 0); saveCfg("left", 0); Quickshell.execDetached(["notify-send", "-a", "Focus", "Focus Timer", "Time's up"]); }

    DWText { x: 16; y: 15; text: "Focus"; kind: "semibold"; font.pixelSize: 13; color: w.orange
        MouseArea { anchors.fill: parent; anchors.margins: -4; enabled: !w.running; cursorShape: Qt.PointingHandCursor
            onClicked: { w.saveCfg("length", w.lengths[(w.lengths.indexOf(w.length) + 1) % w.lengths.length]); w.reset(); } } }
    DWText { x: w.width - 96; y: 17; width: 80; horizontalAlignment: Text.AlignRight; text: w.phase; font.pixelSize: 11; color: w.fg2 }

    Canvas {
        id: ring
        x: 62 - 46; y: 97 - 46; width: 92; height: 92
        property real frac: w.total > 0 ? w.left / w.total : 0
        property color trackC: w.fill
        property color arcC: w.orange
        onFracChanged: requestPaint()
        onTrackCChanged: requestPaint()
        onArcCChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"), c = 46, r = 41.5;
            g.reset(); g.lineWidth = 9; g.lineCap = "round";
            g.strokeStyle = trackC; g.beginPath(); g.arc(c, c, r, 0, Math.PI * 2); g.stroke();
            if (frac * 360 > 0.5) { g.strokeStyle = arcC; g.beginPath(); g.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + frac * Math.PI * 2); g.stroke(); }
        }
    }
    DWText { x: 62 - 41.5; y: 97 - 13; width: 83; height: 26; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
             text: Math.floor(w.left / 60) + ":" + ("0" + (w.left % 60)).slice(-2); kind: "semibold"; font.pixelSize: 20; color: w.fg }

    Rectangle {   // play / pause
        x: w.width - 16 - 14 - 14; y: 80 - 14; width: 28; height: 28; radius: 14; color: w.orange
        Row { visible: w.running; anchors.centerIn: parent; spacing: 2.4
            Rectangle { width: 3.2; height: 11; color: w.onAccent } Rectangle { width: 3.2; height: 11; color: w.onAccent } }
        Canvas { visible: !w.running; anchors.fill: parent
            property color c: w.onAccent
            onCChanged: requestPaint()
            onPaint: { const g = getContext("2d"); g.reset(); g.fillStyle = c; g.beginPath(); g.moveTo(14 - 4.2, 14 - 6); g.lineTo(14 - 4.2, 14 + 6); g.lineTo(14 + 6, 14); g.closePath(); g.fill(); } }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.running ? w.pause() : w.start() }
    }
    Rectangle {   // reset
        x: w.width - 16 - 14 - 14; y: 116 - 14; width: 28; height: 28; radius: 14; color: w.fill
        Canvas { anchors.fill: parent
            property color c: w.fg
            onCChanged: requestPaint()
            onPaint: {
                const g = getContext("2d"), cx = 14, cy = 14, ar = 5.5;
                g.reset(); g.strokeStyle = c; g.fillStyle = c; g.lineWidth = 1.7; g.lineCap = "round";
                g.beginPath(); g.arc(cx, cy, ar, -Math.PI / 3, -Math.PI / 3 + Math.PI * 300 / 180); g.stroke();
                const ax = cx + ar * Math.cos(-Math.PI / 3), ay = cy + ar * Math.sin(-Math.PI / 3), s = 3.2;
                g.beginPath(); g.moveTo(ax - s, ay - s * 1.2); g.lineTo(ax + s * 1.3, ay - s * 0.2); g.lineTo(ax - s * 0.3, ay + s * 1.2); g.closePath(); g.fill();
            } }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.reset() }
    }
}
