import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl as Impl
import "../../"

AbstractButton {
    id: b
    property string symbol: ""
    property bool vector: false
    property color ink: RemindersStyle.icon
    property bool selected: false
    property bool glass: false
    property string caption: ""
    implicitWidth: caption ? Math.max(52, label.implicitWidth + 24) : 34
    implicitHeight: 34
    hoverEnabled: true
    activeFocusOnTab: true
    focusPolicy: Qt.TabFocus
    Accessible.name: text
    ToolTip.visible: hovered && text !== ""
    ToolTip.text: text
    ToolTip.delay: 650
    opacity: enabled ? 1 : 0.3
    background: Rectangle {
        radius: height / 2
        color: b.down ? RemindersStyle.pressed : b.selected ? RemindersStyle.selection : b.hovered ? RemindersStyle.hover : b.glass ? RemindersStyle.capsule : "transparent"
        border.width: b.activeFocus ? 2 : 0
        border.color: RemindersStyle.accent
    }
    contentItem: Item {
        Impl.IconImage {
            id: icon
            anchors.centerIn: parent
            width: b.symbol.startsWith("chevron") ? 11 : 17; height: b.symbol.startsWith("chevron") ? 11 : 17
            source: b.symbol ? Qt.resolvedUrl("../../assets/" + (b.vector ? "sf/"+b.symbol+".svg" : "reminders/"+b.symbol+".png")) : ""
            sourceSize: Qt.size(34, 34)
            fillMode: Image.PreserveAspectFit
            color: b.ink
            visible: b.symbol !== ""
        }
        Text { id: label; anchors.centerIn: parent; text: b.caption; color: b.ink; font.pixelSize: MacTokens.bodySize; font.family: Theme.fontFamily; visible: b.caption !== "" }
    }
}
