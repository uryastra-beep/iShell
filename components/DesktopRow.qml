import QtQuick
import "../"

// A row of the desktop context menu (macOS): optional SF Symbol, label, optional submenu chevron.
Item {
    id: r
    property string text: ""
    property string svg: ""
    property bool submenu: false
    property bool separator: false
    property bool active: false          // submenu open
    signal triggered()
    signal hovered()

    width: parent ? parent.width : 0
    implicitHeight: separator ? 11 : 24
    height: implicitHeight

    Rectangle {
        visible: !r.separator
        anchors.fill: parent
        radius: 8
        color: (area.containsMouse || r.active) && r.enabled ? Theme.menuHover : "transparent"
    }
    Rectangle {
        visible: r.separator
        anchors { left: parent.left; right: parent.right; leftMargin: 11; rightMargin: 11; verticalCenter: parent.verticalCenter }
        height: 1
        color: Theme.menuSep
    }
    Image {
        visible: !r.separator && r.svg !== ""
        x: 11
        anchors.verticalCenter: parent.verticalCenter
        width: 14
        height: 14
        source: r.svg === "" ? "" : "file://" + Qt.resolvedUrl("../assets/sf/" + r.svg + ".svg").toString().replace("file://", "")
        sourceSize: Qt.size(32, 32)
        fillMode: Image.PreserveAspectFit
        opacity: r.enabled ? 1 : 0.4
    }
    Text {
        visible: !r.separator
        x: 30
        anchors.verticalCenter: parent.verticalCenter
        text: r.text
        color: (area.containsMouse || r.active) && r.enabled ? "white" : (r.enabled ? Theme.menuText : Theme.menuDisabled)
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.weight: Font.Medium
        font.letterSpacing: -0.2
    }
    Image {
        visible: r.submenu
        anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter }
        width: 9
        height: 11
        source: "file://" + Qt.resolvedUrl("../assets/sf/chevron.right.svg").toString().replace("file://", "")
        sourceSize: Qt.size(24, 24)
        fillMode: Image.PreserveAspectFit
        opacity: r.enabled ? 0.85 : 0.35
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: !r.separator
        hoverEnabled: true
        onContainsMouseChanged: if (containsMouse) r.hovered()
        onClicked: if (r.enabled) r.triggered()
    }
}
