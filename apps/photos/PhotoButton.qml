import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl as Impl
import "../../"

AbstractButton {
    id: b
    property string symbol: ""
    property color ink: PhotoStyle.icon
    property bool selected: false
    property bool glass: false
    property string caption: ""
    implicitWidth: caption ? Math.max(52, label.implicitWidth + 24) : 34
    implicitHeight: 34
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: text
    ToolTip.visible: hovered && text !== ""
    ToolTip.text: text
    ToolTip.delay: 650
    opacity: enabled ? 1 : 0.3
    background: Rectangle {
        radius: height / 2
        color: b.down ? PhotoStyle.pressed : b.selected ? PhotoStyle.selection : b.hovered ? PhotoStyle.hover : b.glass ? PhotoStyle.capsule : "transparent"
        border.width: b.activeFocus ? 2 : 0
        border.color: PhotoStyle.accent
    }
    contentItem: Item {
        Impl.IconImage {
            id: icon
            anchors.centerIn: parent
            width: 17; height: 17
            source: b.symbol ? Qt.resolvedUrl("../../assets/" + (b.symbol.startsWith("photos/") ? b.symbol + ".png" : "sf/" + b.symbol + ".svg")) : ""
            sourceSize: Qt.size(34, 34)
            fillMode: Image.PreserveAspectFit
            color: b.ink
            visible: b.symbol !== ""
        }
        Text { id: label; anchors.centerIn: parent; text: b.caption; color: b.ink; font.pixelSize: 13; font.family: Theme.fontFamily; visible: b.caption !== "" }
    }
}
