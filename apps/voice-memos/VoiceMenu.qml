import QtQuick
import QtQuick.Controls
import "../../"
Menu {
    id: menu
    popupType: Popup.Item
    width: 244
    padding: 6
    palette.text: VoiceStyle.text
    palette.windowText: VoiceStyle.text
    palette.buttonText: VoiceStyle.text
    palette.highlight: VoiceStyle.selection
    palette.highlightedText: VoiceStyle.text
    font.family: Theme.fontFamily
    font.pixelSize: 13
    background: Rectangle { radius: 13; color: VoiceStyle.dark ? "#2b2b2b" : "#fbfbfd"; border.width: 1; border.color: VoiceStyle.line }
    delegate: MenuItem {
        id: item
        implicitHeight: 31
        leftPadding: 28; rightPadding: 12
        contentItem: Text { text: item.text; color: item.enabled ? VoiceStyle.text : VoiceStyle.secondary; font: item.font; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        indicator: Text { x: 9; anchors.verticalCenter: parent.verticalCenter; visible: item.checked; text: "✓"; font.pixelSize: 12; color: VoiceStyle.text }
        background: Rectangle { radius: 7; color: item.highlighted ? VoiceStyle.hover : "transparent" }
    }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic } }
}
