import QtQuick
import "../mac"

// Selection circle (20 px) with a 28 px hit area.
Item {
    id: c
    property bool checked: false
    property string tip: ""
    signal toggled(bool v)
    width: 28; height: 28
    Accessible.name: tip; Accessible.role: Accessible.CheckBox; Accessible.checked: checked
    Rectangle {
        anchors.centerIn: parent; width: 20; height: 20; radius: 10
        color: c.checked ? AirStyle.accent : "#333335"
        border.width: c.checked ? 0 : 1.5; border.color: AirStyle.faint
        scale: ma.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 200 } }
        MacIcon { visible: c.checked; anchors.centerIn: parent; symbol: "checkmark"; size: 12; color: "#ffffff" }
    }
    MouseArea { id: ma; anchors.fill: parent; onClicked: c.toggled(!c.checked) }
}
