import QtQuick

// Round button: 67 across; pressed it grows 1.24x and lightens, like the iPhone's.
Item {
    id: rb
    property real d: CC.u
    property bool on: false
    property color onColor: CC.blue
    property string icon: ""
    property real iconSize: 28
    signal clicked()
    signal held()
    width: d
    height: d
    scale: ma.pressed ? 1.24 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    CCSurf {
        anchors.fill: parent
        radius: width / 2
        color: rb.on ? rb.onColor : (ma.pressed ? Qt.rgba(1, 1, 1, 0.42) : CC.off)
        Behavior on color { ColorAnimation { duration: 160 } }
    }
    CCIcon { anchors.centerIn: parent; visible: rb.icon !== ""; name: rb.icon; size: rb.iconSize }
    MouseArea { id: ma; anchors.fill: parent; onClicked: rb.clicked(); onPressAndHold: rb.held() }
}
