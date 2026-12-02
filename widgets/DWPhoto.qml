import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../"

// Photo Frame (medium): just the picture. A folder of photos (default ~/Pictures) changes every hour, or click for the next one.
// Right side of the card (top-right dot) is the folder setting: click an empty frame to choose where the photos are.
DWCard {
    id: w
    plain: true
    readonly property string folder: cv("folder", Quickshell.env("HOME") + "/Pictures")
    property var photos: []
    property int idx: 0

    Process {
        id: lister
        command: ["sh", "-c", "find \"$1\" -maxdepth 3 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) 2>/dev/null | shuf | head -300", "sh", w.folder]
        stdout: StdioCollector { onStreamFinished: { w.photos = text.trim() === "" ? [] : text.trim().split("\n"); w.idx = 0; } }
    }
    onFolderChanged: lister.running = true
    Component.onCompleted: lister.running = true
    Timer { interval: 3600000; repeat: true; running: w.photos.length > 1; onTriggered: w.idx = (w.idx + 1) % w.photos.length }

    Rectangle { anchors.fill: parent; radius: 22; color: "#1f2340" }
    Image {
        id: img
        anchors.fill: parent
        visible: false
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: w.width * 2; sourceSize.height: w.height * 2
        source: w.photos.length ? "file://" + w.photos[w.idx % w.photos.length] : ""
    }
    Item { id: maskSrc; anchors.fill: parent; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: 22 } }
    MultiEffect {
        anchors.fill: parent
        visible: img.status === Image.Ready
        source: img
        maskEnabled: true
        maskSource: maskSrc
        saturation: w.vib ? -1 : 0
    }
    DWText { visible: w.photos.length === 0; x: 16; y: 62; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; kind: "semibold"; font.pixelSize: 15; color: "white"; text: "No photos found" }
    DWText { visible: w.photos.length === 0; x: 16; y: 86; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Qt.rgba(1, 1, 1, 0.7); text: w.folder + "  ·  click to change" }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (w.photos.length) w.idx = (w.idx + 1) % w.photos.length; else folderInput.open(w.folder)
    }
    DWInput { id: folderInput; card: w; x: 16; y: 110; width: w.width - 32; placeholder: "Folder with photos"; onSubmitted: t => w.saveCfg("folder", t.trim()); z: 2 }
}
