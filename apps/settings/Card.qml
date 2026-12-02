import QtQuick
import "../../"
import QtQuick.Layouts

// A grouped card: rounded, with its rows stacked and hairlines between them.
Rectangle {
    id: card
    default property alias rows: col.data
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight
    radius: 10
    color: Pal.card
    border.width: 1
    border.color: Pal.separator
    clip: true
    Column { id: col; width: parent.width }
}
