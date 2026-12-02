import QtQuick

// Small macOS push button. prominent = filled with the accent colour.
Rectangle {
    id: b
    property string text: ""
    property bool prominent: false
    property bool danger: false
    signal clicked()
    implicitWidth: label.implicitWidth + 22; implicitHeight: 24; radius: 6
    color: prominent ? Pal.accent : (Pal.dark ? "#3d3b39" : "#ffffff")
    border.width: prominent ? 0 : 1; border.color: Pal.separator
    opacity: area.pressed ? 0.7 : 1
    Text {
        id: label; anchors.centerIn: parent; text: b.text
        font.family: Pal.font; font.pixelSize: 13
        color: b.prominent ? "#ffffff" : b.danger ? "#ff453a" : Pal.text
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: b.clicked() }
}
