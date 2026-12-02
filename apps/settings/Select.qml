import QtQuick
import "../../"
import QtQuick.Controls

// macOS pop-up button: shows the current value with the up/down chevrons and opens a small menu.
Item {
    id: sel
    property var options: []              // [{ value: "x", label: "X" }]
    property string value: ""
    signal picked(string value)
    readonly property string currentLabel: {
        for (const o of options) if (o.value === value) return o.label;
        return options.length ? options[0].label : "";
    }
    implicitWidth: label.implicitWidth + 40
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: Pal.dark ? "#3d3b39" : "#ffffff"
        border.width: 1; border.color: Pal.separator
    }
    Text { id: label; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
           text: sel.currentLabel; color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
    Text { anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
           text: "\u{f0140}\u{f0143}"; color: Pal.dim; font.family: Theme.iconFont; font.pixelSize: 9 }
    MouseArea { anchors.fill: parent; onClicked: menu.opened ? menu.close() : menu.open() }

    Popup {
        id: menu
        y: sel.height + 4
        x: sel.width - width
        padding: 4
        width: Math.max(sel.width, 170)
        background: Rectangle { radius: 10; color: Pal.dark ? "#383634" : "#fbfaf8"; border.width: 1; border.color: Pal.separator }
        contentItem: Column {
            spacing: 1
            Repeater {
                model: sel.options
                delegate: Rectangle {
                    required property var modelData
                    width: menu.width - 8; height: 26; radius: 6
                    color: hit.containsMouse ? Pal.accent : "transparent"
                    Text { anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                           text: modelData.label; font.family: Pal.font; font.pixelSize: 13
                           color: hit.containsMouse ? "#ffffff" : Pal.text }
                    Text { visible: modelData.value === sel.value; anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
                           text: "\u{f012c}"; font.family: Theme.iconFont; font.pixelSize: 12
                           color: hit.containsMouse ? "#ffffff" : Pal.text }
                    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true
                                onClicked: { sel.picked(modelData.value); menu.close(); } }
                }
            }
        }
    }
}
