import QtQuick
import "../"

// One notification, drawn like macOS: app icon, bold title with the time on the right, the body
// under it, an attached image as a thumbnail. On hover a close button sits on the top-left corner
// and the app's actions show as buttons. A click runs the default action (or brings up the app).
// Used by the banners and by Notification Center; it is a GlassPanel, so it gets real glass
// wherever the host hands it a backdrop.
GlassPanel {
    id: card
    property var entry: null
    property bool closable: true
    property bool showTime: true
    property int bodyLines: 4
    signal closeClicked()
    signal clicked()
    signal action(string id)

    readonly property bool hovered: hover.hovered || ch.containsMouse
    readonly property bool hasIcon: entry !== null && entry.icon !== ""
    readonly property bool hasImage: entry !== null && entry.image !== ""
    readonly property var buttons: entry ? entry.actions.filter(a => a.id !== "default" && a.text !== "") : []

    pad: 12
    radius: 20                                   // kit: front card corners 20

    Item { parent: card; anchors.fill: parent; HoverHandler { id: hover } }

    Item {
        width: parent.width
        height: Math.max(32, textCol.implicitHeight) + (actionRow.visible ? actionRow.height + 10 : 0)

        // app icon (an image with no app icon takes its place)
        Item {
            id: iconBox
            width: 32; height: 32                    // kit: app icon 32x32
            Image {
                id: icon
                anchors.fill: parent
                source: card.hasIcon ? card.entry.icon : card.hasImage ? card.entry.image : ""
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectFit
                asynchronous: true; smooth: true; mipmap: true
                visible: status === Image.Ready
            }
            Rectangle {   // nothing to show: a tile with the app's initial
                anchors.fill: parent
                visible: icon.status !== Image.Ready
                radius: 7
                color: Qt.rgba(1, 1, 1, 0.16)
                Text {
                    anchors.centerIn: parent
                    text: card.entry && card.entry.app ? card.entry.app.charAt(0).toUpperCase() : "\u{f009a}"
                    color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 17; font.weight: Font.DemiBold
                }
            }
        }

        Column {
            id: textCol
            anchors { left: iconBox.right; leftMargin: 14; right: thumb.visible ? thumb.left : parent.right; rightMargin: thumb.visible ? 10 : 0 }
            spacing: 1
            Item {
                width: parent.width; height: title.implicitHeight
                Text {
                    id: title
                    anchors { left: parent.left; right: time.left; rightMargin: 8 }
                    text: card.entry ? (card.entry.summary || card.entry.app) : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold
                }
                Text {
                    id: time
                    visible: card.showTime
                    anchors { right: parent.right; baseline: title.baseline }
                    text: card.entry ? Notifs.ago(card.entry.time) : ""
                    color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 11
                }
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: !card.entry ? "" : !Settings.notifPreviews ? I18n.tr("Notification") : Notifs.plain(card.entry.body)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: card.bodyLines
                elide: Text.ElideRight
                color: Qt.rgba(1, 1, 1, 0.86); font.family: Theme.fontFamily; font.pixelSize: 13
                lineHeight: 1.08
            }
        }

        // attached image, when there is also an app icon
        Rectangle {
            id: thumb
            visible: card.hasIcon && card.hasImage && Settings.notifPreviews
            anchors.right: parent.right
            width: 32; height: 32; radius: 6             // kit: attachment image 32x32, corners 6
            color: "transparent"
            clip: true
            Image {
                anchors.fill: parent
                source: thumb.visible ? card.entry.image : ""
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        // the app's actions ("Reply", "Mark as read", ...)
        Row {
            id: actionRow
            visible: card.buttons.length > 0 && card.hovered
            anchors { left: textCol.left; bottom: parent.bottom }
            height: 26; spacing: 6
            Repeater {
                model: card.buttons
                delegate: Rectangle {
                    required property var modelData
                    width: Math.min(140, label.implicitWidth + 22); height: 26; radius: 13
                    color: ah.containsMouse ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.16)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                    Text {
                        id: label
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 118); elide: Text.ElideRight
                        text: modelData.text
                        color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
                    }
                    MouseArea { id: ah; anchors.fill: parent; hoverEnabled: true; z: 2; onClicked: card.action(modelData.id) }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            z: -1
            cursorShape: Qt.PointingHandCursor
            onClicked: card.clicked()
        }
    }

    // close button, half outside the top-left corner
    Rectangle {
        parent: card
        visible: card.closable && card.hovered
        x: -7; y: -7; z: 10
        width: 22; height: 22; radius: 11
        color: ch.containsMouse ? Qt.rgba(0.30, 0.30, 0.33, 0.95) : Qt.rgba(0.20, 0.20, 0.23, 0.92)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)
        Text { anchors.centerIn: parent; text: "\u{f0156}"; color: Theme.fg; font.family: Theme.iconFont; font.pixelSize: 12 }
        MouseArea { id: ch; anchors.fill: parent; hoverEnabled: true; onClicked: card.closeClicked() }
    }
}
