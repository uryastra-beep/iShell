import QtQuick
import QtQuick.Effects
import "../mac"

// File thumbnail: the picture itself for images, otherwise the kind icon on a dark plate.
Item {
    id: t
    property var file: ({})
    property real size: 44
    width: size; height: size
    readonly property string sym: ({ image: "photo", video: "film", audio: "music.note", pdf: "document", doc: "document", archive: "document.on.document", code: "document", other: "document" })[file.kind || "other"] || "document"
    Rectangle {
        id: plate
        anchors.fill: parent; radius: 10
        gradient: Gradient { GradientStop { position: 0; color: "#333335" } GradientStop { position: 1; color: "#262626" } }
        border.width: 1; border.color: AirStyle.line
        MacIcon { visible: img.status !== Image.Ready; anchors.centerIn: parent; symbol: t.sym; size: t.size * 0.42; color: AirStyle.dim }
    }
    Image {
        id: img
        anchors.fill: parent; visible: false; asynchronous: true; cache: true
        source: t.file.kind === "image" && t.file.path ? "file://" + encodeURI(t.file.path) : ""
        sourceSize: Qt.size(t.size * 2, t.size * 2); fillMode: Image.PreserveAspectCrop
    }
    Rectangle { id: mask; anchors.fill: parent; radius: 10; visible: false; layer.enabled: true }
    MultiEffect {
        anchors.fill: parent; source: img; visible: img.status === Image.Ready
        maskEnabled: true; maskSource: mask
    }
}
