import QtQuick

// On/off switch (44x26). The thumb stretches while pressed. Parent owns `checked`; `toggled(v)` asks for the change.
Item {
    id: s
    property bool checked: false
    property string tip: ""
    signal toggled(bool v)
    width: 44; height: 26
    Accessible.name: tip; Accessible.role: Accessible.CheckBox; Accessible.checked: checked
    Rectangle { anchors.fill: parent; radius: 13; color: s.checked ? AirStyle.ok : AirStyle.press; Behavior on color { ColorAnimation { duration: 200 } } }
    Rectangle {
        id: thumb
        y: 2; height: 22; radius: 11; color: "#f7f8fa"
        width: ma.pressed ? 27 : 22
        x: s.checked ? (ma.pressed ? 15 : 20) : 2
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        border.width: 0
    }
    MouseArea { id: ma; anchors.fill: parent; onClicked: s.toggled(!s.checked) }
}
