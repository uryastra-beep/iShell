import QtQuick
import "../../"

// One row of a card: title (and optional subtitle) on the left, a control on the right.
Item {
    id: row
    property string title: ""
    property string subtitle: ""
    property bool separator: true          // hairline under the row
    property bool clickable: false         // the whole row reacts to a click
    signal activated()
    default property alias control: slot.data
    width: parent ? parent.width : 0
    implicitHeight: Math.max(44, text.implicitHeight + 20)

    Rectangle { anchors.fill: parent; visible: row.clickable && rowArea.containsMouse; color: Pal.hover }
    MouseArea { id: rowArea; anchors.fill: parent; enabled: row.clickable; hoverEnabled: true; onClicked: row.activated() }

    Column {
        id: text
        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter; right: slot.left; rightMargin: 12 }
        Text { text: row.title; color: Pal.text; font.family: Pal.font; font.pixelSize: 13; elide: Text.ElideRight; width: parent.width }
        Text { visible: row.subtitle !== ""; text: row.subtitle; color: Pal.dim; font.family: Pal.font; font.pixelSize: 11; wrapMode: Text.Wrap; width: parent.width }
    }
    Item {
        id: slot
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        width: childrenRect.width; height: childrenRect.height
    }
    Rectangle {
        visible: row.separator
        anchors { left: parent.left; leftMargin: 14; right: parent.right; bottom: parent.bottom }
        height: 1; color: Pal.separator
    }
}
