import QtQuick

// macOS slider: thin track filled with the accent colour and a white knob. value is 0..1.
Item {
    id: s
    property real value: 0
    signal moved(real value)
    implicitWidth: 220; implicitHeight: 22

    Rectangle {
        id: track
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: 4; radius: 2
        color: Pal.dark ? "#4a4846" : "#d6d2ca"
        Rectangle { width: parent.width * Math.max(0, Math.min(1, s.value)); height: parent.height; radius: 2; color: Pal.accent }
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(1, s.value)) * (s.width - width)
        width: 18; height: 18; radius: 9; color: "#ffffff"
        border.width: 1; border.color: Pal.dark ? "#00000055" : "#c9c5bd"
    }
    MouseArea {
        anchors.fill: parent
        function setFrom(mx) { s.moved(Math.max(0, Math.min(1, (mx - 9) / Math.max(1, s.width - 18)))); }
        onPressed: mouse => setFrom(mouse.x)
        onPositionChanged: mouse => { if (pressed) setFrom(mouse.x); }
    }
}
