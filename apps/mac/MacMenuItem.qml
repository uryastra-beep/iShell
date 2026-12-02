import QtQuick
import "."

Item {
    id: r
    property string text: ""
    property string symbol: ""
    property bool checked: false
    property bool separator: false
    property string trailing: ""
    signal triggered()
    width: parent ? parent.width : 0
    height: separator ? 11 : 24
    opacity: enabled ? 1 : 0.4
    Rectangle { visible: !r.separator; anchors.fill: parent; radius: 8; color: area.containsMouse && r.enabled ? "#0069f9" : "transparent" }
    Rectangle { visible: r.separator; anchors { left: parent.left; right: parent.right; leftMargin: 11; rightMargin: 11; verticalCenter: parent.verticalCenter } height: 1; color: MacStyle.sep }
    MacIcon { visible: r.checked; x: 9; anchors.verticalCenter: parent.verticalCenter; symbol: "checkmark"; size: 11; color: area.containsMouse ? "white" : MacStyle.text }
    MacIcon { visible: !r.checked && r.symbol !== ""; x: 9; anchors.verticalCenter: parent.verticalCenter; symbol: r.symbol; size: 13; color: area.containsMouse && r.enabled ? "white" : MacStyle.text }
    Text { visible: !r.separator; x: 30; anchors.verticalCenter: parent.verticalCenter; text: r.text; font.family: MacStyle.font; font.pixelSize: 13; font.weight: Font.Medium
        color: area.containsMouse && r.enabled ? "white" : MacStyle.text }
    Text { visible: r.trailing !== ""; anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } text: r.trailing; font.family: MacStyle.font; font.pixelSize: 12
        color: area.containsMouse && r.enabled ? Qt.rgba(1, 1, 1, 0.8) : MacStyle.dim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; enabled: !r.separator && r.enabled; onClicked: r.triggered() }
}
