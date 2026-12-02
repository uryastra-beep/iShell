import QtQuick
import "../"

// One row of a menu: label, optional shortcut hint, accent highlight on hover.
// confirm: the first click arms the row ("Click again to confirm"), the second one fires it.
Item {
    id: r
    property string text: ""
    property string hint: ""
    property string glyph: ""
    property bool separator: false
    property bool confirm: false
    property bool danger: false
    property bool armed: false
    readonly property bool hovered: area.containsMouse
    signal triggered()

    width: parent ? parent.width : 0
    implicitHeight: separator ? 11 : 24
    height: implicitHeight

    Rectangle {
        visible: !r.separator
        anchors.fill: parent
        radius: 8
        color: area.containsMouse && r.enabled ? (r.armed || r.danger ? Theme.red : Theme.menuHover) : "transparent"
    }
    Rectangle {
        visible: r.separator
        anchors { left: parent.left; right: parent.right; leftMargin: 11; rightMargin: 11; verticalCenter: parent.verticalCenter }
        height: 1; color: Theme.menuSep
    }
    Text {
        visible: !r.separator && r.glyph !== ""
        anchors { left: parent.left; leftMargin: 11; verticalCenter: parent.verticalCenter }
        text: r.glyph; color: area.containsMouse && r.enabled ? "white" : (r.enabled ? Theme.menuText : Theme.menuDisabled)
        font.family: Theme.iconFont; font.pixelSize: 14
    }
    Text {
        visible: !r.separator
        anchors { left: parent.left; leftMargin: r.glyph !== "" ? 34 : 11; right: hint.visible ? hint.left : parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter }
        text: r.armed ? I18n.tr("Click again to confirm") : r.text
        color: area.containsMouse && r.enabled ? "white" : (r.enabled ? Theme.menuText : Theme.menuDisabled)
        elide: Text.ElideRight
        font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium; font.letterSpacing: -0.2
    }
    Text {
        id: hint
        visible: !r.separator && r.hint !== "" && !r.armed
        anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter }
        text: r.hint; color: area.containsMouse && r.enabled ? "white" : Theme.menuDisabled
        font.family: Theme.fontFamily; font.pixelSize: Theme.textSize
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: !r.separator && r.enabled
        hoverEnabled: true
        onContainsMouseChanged: if (!containsMouse) r.armed = false
        onClicked: {
            if (r.confirm && !r.armed) { r.armed = true; return; }
            r.armed = false;
            r.triggered();
        }
    }
}
