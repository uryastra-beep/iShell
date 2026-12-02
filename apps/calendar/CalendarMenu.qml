import QtQuick
import QtQuick.Controls
import "../../"
Menu {
    id: menu
    popupType: Popup.Item
    width: 244
    padding: 6
    palette.text: CalendarStyle.text
    palette.windowText: CalendarStyle.text
    palette.buttonText: CalendarStyle.text
    palette.highlight: CalendarStyle.selection
    palette.highlightedText: CalendarStyle.text
    font.family: Theme.fontFamily
    font.pixelSize: 13
    background: Rectangle { radius: 13; color: CalendarStyle.dark ? "#2b2b2b" : "#fbfbfd"; border.width: 1; border.color: CalendarStyle.line }
    delegate: MenuItem {
        id: item
        implicitHeight: 31
        leftPadding: 28; rightPadding: 12
        contentItem: Text { text: item.text; color: item.enabled ? CalendarStyle.text : CalendarStyle.secondary; font: item.font; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        indicator: Text { x: 9; anchors.verticalCenter: parent.verticalCenter; visible: item.checked; text: "✓"; font.pixelSize: 12; color: CalendarStyle.text }
        background: Rectangle { radius: 7; color: item.highlighted ? CalendarStyle.hover : "transparent" }
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic } }
}
