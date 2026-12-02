import QtQuick

// macOS switch.
Rectangle {
    id: t
    property bool checked: false
    signal toggled(bool value)
    implicitWidth: 38; implicitHeight: 22; radius: 11
    color: checked ? Pal.accent : (Pal.dark ? "#5a5856" : "#d4d0c8")
    Behavior on color { ColorAnimation { duration: 140 } }
    Rectangle {
        y: 2; width: 18; height: 18; radius: 9; color: "#ffffff"
        x: t.checked ? parent.width - width - 2 : 2
        Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; onClicked: t.toggled(!t.checked) }
}
