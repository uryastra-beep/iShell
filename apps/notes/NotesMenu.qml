import QtQuick
import QtQuick.Controls
import "../../"
Menu {
    id: menu
    popupType: Popup.Item
    width: 244
    padding: 6
    palette.text: NotesStyle.text
    palette.windowText: NotesStyle.text
    palette.buttonText: NotesStyle.text
    palette.highlight: NotesStyle.selection
    palette.highlightedText: NotesStyle.text
    font.family: Theme.fontFamily
    font.pixelSize: 13
    background: Rectangle { radius: 13; color: NotesStyle.dark ? "#2b2b2b" : "#fbfbfd"; border.width: 1; border.color: NotesStyle.line }
    delegate: MenuItem {
        id: item
        implicitHeight: 31
        leftPadding: 28; rightPadding: 12
        contentItem: Text { text: item.text; color: item.enabled ? NotesStyle.text : NotesStyle.secondary; font: item.font; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        indicator: Text { x: 9; anchors.verticalCenter: parent.verticalCenter; visible: item.checked; text: "✓"; font.pixelSize: 12; color: NotesStyle.text }
        background: Rectangle { radius: 7; color: item.highlighted ? NotesStyle.hover : "transparent" }
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic } }
}
