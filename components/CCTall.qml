import QtQuick

// Tall slider: 67 x 149 capsule, white fill rising from the bottom, icon 34 above the bottom, no percentage.
Item {
    id: ts
    property real value: 0
    property string icon: ""
    signal moved(real v)
    width: CC.u
    height: 2 * CC.u + 15.4
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.rgba(1, 1, 1, 0.20)
        clip: true
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.10)
        Rectangle {
            width: parent.width
            height: Math.max(parent.width, parent.height * ts.value)
            anchors.bottom: parent.bottom
            radius: parent.radius
            color: CC.fill
            Behavior on height { enabled: !sma.pressed; NumberAnimation { duration: 120 } }
        }
    }
    CCIcon { x: (parent.width - width) / 2; y: parent.height - 34 - height / 2; name: ts.icon; size: 26 }
    MouseArea {
        id: sma
        anchors.fill: parent
        onPressed: mouse => ts.moved(Math.max(0, Math.min(1, 1 - mouse.y / ts.height)))
        onPositionChanged: mouse => { if (pressed) ts.moved(Math.max(0, Math.min(1, 1 - mouse.y / ts.height))); }
    }
}
