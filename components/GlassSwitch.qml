import QtQuick
import "../"

// Small switch for glass panels.
Rectangle {
    id: t
    property bool checked: false
    signal toggled(bool value)
    implicitWidth: 38; implicitHeight: 22; radius: 11
    color: checked ? Theme.blue : Qt.rgba(1, 1, 1, 0.22)
    Behavior on color { ColorAnimation { duration: Theme.fast } }
    Rectangle {
        y: 2; width: 18; height: 18; radius: 9; color: "#ffffff"
        x: t.checked ? parent.width - width - 2 : 2
        Behavior on x { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; onClicked: t.toggled(!t.checked) }
}
