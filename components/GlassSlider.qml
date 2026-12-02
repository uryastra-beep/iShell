import QtQuick
import "../"

// Control Center slider: a pill that fills from the left, with its icon inside. Bind `value` (0..1)
// and handle moved(v); the slider never changes `value` itself.
Item {
    id: s
    property real value: 0
    property string glyph: ""
    signal moved(real v)
    implicitHeight: 28

    Rectangle {
        anchors.fill: parent; radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.16)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
    }
    Rectangle {
        width: Math.max(height, parent.width * Math.max(0, Math.min(1, s.value)))
        height: parent.height; radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.92)
    }
    Text {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        text: s.glyph; color: Qt.rgba(0, 0, 0, 0.55)
        font.family: Theme.iconFont; font.pixelSize: 15
    }
    MouseArea {
        anchors.fill: parent
        function setFrom(x) { s.moved(Math.max(0, Math.min(1, x / width))); }
        onPressed: mouse => setFrom(mouse.x)
        onPositionChanged: mouse => { if (pressed) setFrom(mouse.x); }
    }
}
