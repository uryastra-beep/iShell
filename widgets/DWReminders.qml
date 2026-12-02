import QtQuick
import "../"

// Reminders (medium): the open count on the left, up to four on the right. Click a circle to tick it off, click the
// left side or the empty list to add one, click a ticked reminder's text to delete it, wheel to scroll.
DWCard {
    id: w
    readonly property var items: cv("items", [])
    readonly property var rows: items.map((it, i) => ({ i: i, t: it.t, done: it.done === true })).sort((a, b) => (a.done === b.done) ? a.i - b.i : (a.done ? 1 : -1))
    readonly property int open: rows.filter(r => !r.done).length
    property int scroll: 0
    readonly property int maxScroll: Math.max(0, rows.length - 4)
    readonly property real listX: 16 + 100 + 12
    function put(list) { saveCfg("items", list); }
    function toggle(i) { const l = items.slice(); l[i] = { t: l[i].t, done: !l[i].done }; put(l); }
    function remove(i) { const l = items.slice(); l.splice(i, 1); put(l); }

    Rectangle {   // badge
        x: 16; y: 16; width: 28; height: 28; radius: 14; color: w.blue
        Repeater {
            model: 3
            delegate: Item {
                required property int index
                Rectangle { x: 14 - 6; y: 14 - 5 + index * 5 - 1.2; width: 2.4; height: 2.4; radius: 1.2; color: w.onAccent }
                Rectangle { x: 14 - 2; y: 14 - 5 + index * 5 - 0.8; width: 8; height: 1.6; color: w.onAccent }
            }
        }
    }
    DWText { x: 15; y: w.height - 16 - 58; text: w.open; kind: "semibold"; font.pixelSize: 30; color: w.fg }
    DWText { x: 16; y: w.height - 16 - 16; width: 100; text: "Reminders"; kind: "semibold"; font.pixelSize: 13; color: w.blue }

    DWText {
        visible: w.rows.length === 0
        x: w.listX; y: w.height / 2 - 9; width: w.width - 16 - w.listX
        text: "All done. Click to add a reminder."; color: w.fg2
    }
    MouseArea {   // add: the left side and the empty list
        anchors.fill: parent
        onClicked: add.open("")
        onWheel: wheel => w.scroll = Math.max(0, Math.min(w.maxScroll, w.scroll + (wheel.angleDelta.y < 0 ? 1 : -1)))
    }
    Repeater {
        model: w.rows.slice(w.scroll, w.scroll + 4)
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property real rowTop: 14 + index * 35.5
            x: w.listX; y: rowTop; width: w.width - 16 - w.listX; height: 35.5
            Rectangle {   // the circle
                x: 0; y: 35.5 / 2 - 9; width: 18; height: 18; radius: 9
                color: modelData.done ? w.blue : "transparent"
                border.width: modelData.done ? 0 : 1.5; border.color: w.fg2
                Rectangle { visible: modelData.done; anchors.centerIn: parent; width: 6.4; height: 6.4; radius: 3.2; color: w.onAccent }
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: w.toggle(modelData.i) }
            }
            DWText {
                x: 26; width: parent.width - 26; height: 35.5; verticalAlignment: Text.AlignVCenter
                text: modelData.t; color: modelData.done ? w.fg2 : w.fg
                Rectangle { visible: modelData.done; x: 0; y: parent.height / 2 + 1; width: Math.min(parent.width, parent.contentWidth); height: 1; color: w.fg2 }
                MouseArea { anchors.fill: parent; enabled: modelData.done; cursorShape: Qt.PointingHandCursor; onClicked: w.remove(modelData.i) }
            }
            Rectangle { visible: index < Math.min(4, w.rows.length - w.scroll) - 1; x: 26; y: 35.5; width: parent.width - 26; height: 1; color: w.sep }
        }
    }
    DWInput {
        id: add
        card: w
        x: w.listX; y: w.height - 16 - 30; width: w.width - 16 - w.listX
        placeholder: "New reminder"
        onSubmitted: t => { t = t.trim(); if (t !== "") { w.put(w.items.concat([{ t: t, done: false }])); } }
        z: 2
    }
}
