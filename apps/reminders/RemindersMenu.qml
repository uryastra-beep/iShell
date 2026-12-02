import QtQuick
import QtQuick.Controls
import "../../"
Menu {
    id: menu
    popupType: Popup.Item
    width: 244
    padding: 6
    palette.text: RemindersStyle.text
    palette.windowText: RemindersStyle.text
    palette.buttonText: RemindersStyle.text
    palette.highlight: RemindersStyle.selection
    palette.highlightedText: RemindersStyle.text
    font.family: Theme.fontFamily
    font.pixelSize: 13
    background: Rectangle { radius: 13; color: RemindersStyle.dark ? "#2b2b2b" : "#fbfbfd"; border.width: 1; border.color: RemindersStyle.line }
    delegate: MenuItem {
        id: item
        implicitHeight: 31
        leftPadding: 28; rightPadding: 12
        contentItem: Text { text: item.text; color: item.enabled ? RemindersStyle.text : RemindersStyle.secondary; font: item.font; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        indicator: Text { x: 9; anchors.verticalCenter: parent.verticalCenter; visible: item.checked; text: "✓"; font.pixelSize: 12; color: RemindersStyle.text }
        background: Rectangle { radius: 7; color: item.highlighted ? RemindersStyle.hover : "transparent" }
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic } }
}
