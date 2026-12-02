import QtQuick
import "../mac"
import "../../"

// Ruler of a TextEdit document: inches with 1/8 ticks (72 px per inch), the default 0.5" tab stops, left and right margin markers.
// The default tab stops are real (the editor uses the same 36 px distance); margin / tab markers are not draggable.
Item {
    id: r
    property real origin: 5           // x of the text start
    property real textWidth: 600
    property real scrollX: 0
    height: 28
    Rectangle { anchors.fill: parent; color: MacStyle.dark ? "#262626" : "#fafafa" }
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: MacStyle.sep }
    Canvas {
        anchors.fill: parent
        onWidthChanged: requestPaint()
        property color ink: MacStyle.dark ? "#a0a0a0" : "#8a8a8a"
        onInkChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            c.strokeStyle = ink; c.fillStyle = ink; c.lineWidth = 1;
            c.font = "10px sans-serif";
            const ppi = 72;
            for (let i = 0; i * ppi / 8 + r.origin < width + 10; i++) {
                const x = Math.round(r.origin + i * ppi / 8) + 0.5;
                const inch = i % 8 === 0, half = i % 4 === 0;
                const h = inch ? 9 : (half ? 6 : 3);
                c.beginPath(); c.moveTo(x, height - 1); c.lineTo(x, height - 1 - h); c.stroke();
                if (inch) c.fillText(String(i / 8), x + 2, 11);
            }
            // default tab stops every 0.5 inch
            c.fillStyle = ink;
            for (let t = 36; t * 1 + r.origin < width; t += 36) {
                const x = r.origin + t;
                c.beginPath(); c.moveTo(x - 2, 6); c.lineTo(x - 2, 14); c.lineTo(x + 3, 10); c.closePath(); c.fill();
            }
            // margin markers: left (first line + body), right
            c.fillStyle = MacStyle.dark ? "#d0d0d0" : "#6a6a6a";
            c.beginPath(); c.moveTo(r.origin - 4, 1); c.lineTo(r.origin + 4, 1); c.lineTo(r.origin, 6); c.closePath(); c.fill();
            c.beginPath(); c.moveTo(r.origin - 4, height - 2); c.lineTo(r.origin + 4, height - 2); c.lineTo(r.origin, height - 7); c.closePath(); c.fill();
            const rx = Math.min(width - 6, r.origin + r.textWidth);
            c.beginPath(); c.moveTo(rx - 4, 1); c.lineTo(rx + 4, 1); c.lineTo(rx, 6); c.closePath(); c.fill();
        }
    }
    onTextWidthChanged: Qt.callLater(() => {})
}
