import QtQuick

// Finder-style empty state: centered icon, grey title, dim text, optional action.
Item {
    id: e
    property string title: ""
    property string text: ""
    default property alias icon: iconSlot.data
    property alias action: actionSlot.data
    anchors.fill: parent
    Column {
        anchors.centerIn: parent; width: Math.min(340, parent.width - 48); spacing: 8
        Item { id: iconSlot; width: parent.width; height: childrenRect.height; implicitHeight: childrenRect.height }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: e.title; wrapMode: Text.Wrap; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.DemiBold }
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: e.text; wrapMode: Text.Wrap; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd }
        Item { id: actionSlot; width: parent.width; height: childrenRect.height }
    }
}
