import QtQuick
import "."

// Push button of macOS dialogs: capsule 28 high; primary = accent fill.
Rectangle {
    id: b
    property string text: ""
    property bool primary: false
    property bool destructive: false
    signal clicked()
    implicitWidth: Math.max(72, t.implicitWidth + 28); implicitHeight: 28
    width: parent && parent.fillButtons === true ? parent.cellW : implicitWidth; height: implicitHeight; radius: 14
    color: primary ? (destructive ? MacStyle.danger : MacStyle.accent) : (MacStyle.dark ? Qt.rgba(1, 1, 1, 0.16) : "#ffffff")
    border.width: primary ? 0 : 1; border.color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.12)
    opacity: area.pressed ? 0.75 : 1
    Text { id: t; anchors.centerIn: parent; text: b.text; font.family: MacStyle.font; font.pixelSize: 13; font.weight: Font.Medium
        color: b.primary ? "white" : MacStyle.text }
    MouseArea { id: area; anchors.fill: parent; onClicked: b.clicked() }
}
