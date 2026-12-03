import QtQuick
import "../mac"

// Icon-only button (toolbar, rows). Symbol = SF Symbol name from assets/sf. aria: `tip` is also the accessible name.
Rectangle {
    id: t
    property string symbol: ""
    property real iconSize: 18
    property string tip: ""
    property color tint: "#b6b6b6"
    property color tintHover: "#e5e5e5"
    property bool enabled2: true
    property bool flip: false
    property bool spin: false
    property bool danger: false
    property bool active: false
    default property alias extra: slot.data
    signal clicked()
    implicitWidth: 32; implicitHeight: 28; radius: 6
    color: ma.pressed && enabled2 ? AirStyle.press : (ma.containsMouse && enabled2 ? AirStyle.hover : "transparent")
    opacity: enabled2 ? 1 : 0.4
    Accessible.name: tip; Accessible.role: Accessible.Button
    Behavior on color { ColorAnimation { duration: 120 } }
    Item {
        id: slot
        anchors.centerIn: parent; width: t.iconSize; height: t.iconSize
        rotation: 0
        MacIcon {
            visible: t.symbol !== ""
            anchors.fill: parent; symbol: t.symbol; size: t.iconSize
            color: t.danger && ma.containsMouse ? AirStyle.bad : (ma.containsMouse && t.enabled2 ? t.tintHover : (t.active ? AirStyle.warn : t.tint))
            transform: Scale { origin.x: t.iconSize / 2; xScale: t.flip ? -1 : 1 }
        }
        RotationAnimator on rotation { running: t.spin; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: t.enabled2; onClicked: t.clicked() }
}
