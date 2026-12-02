import QtQuick
import Quickshell
import Quickshell.Io
import "."

// The "Open" sheet shared by Preview and TextEdit: a path field, the folder's list (folders first, then the files the app can open)
// and Cancel. `filter` is a regular expression on the file name ("" = every file); `chosen(path)` fires when a file is picked.
Item {
    id: op
    property bool shown: false
    property string dir: Quickshell.env("HOME")
    property string filter: ""
    property string title: "Open"
    property string startDir: ""
    readonly property string home: Quickshell.env("HOME")
    property var entries: []
    signal chosen(string path)
    visible: shown
    anchors.fill: parent
    z: 380

    function go(d) {
        dir = d;
        lister.command = ["python3", Quickshell.shellPath("scripts/desktop-items.py"), d, "0"];
        lister.running = false; lister.running = true;
    }
    onShownChanged: if (shown) go(startDir !== "" ? startDir : MacDirs.documents)
    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: {
                let l = []; try { l = JSON.parse(text); } catch (e) {}
                const re = op.filter !== "" ? new RegExp(op.filter, "i") : null;
                const dirs = l.filter(x => x.kind === "dir"), files = l.filter(x => x.kind !== "dir" && (!re || re.test(x.name)));
                op.entries = dirs.concat(files);
            }
        }
    }

    Rectangle { anchors.fill: parent; color: MacStyle.scrim; MouseArea { anchors.fill: parent; onClicked: op.shown = false } }
    Rectangle {
        anchors.centerIn: parent; width: 460; height: Math.min(420, op.height - 40); radius: 26
        color: MacStyle.dark ? "#2b2b2d" : "#f6f6f6"; border.width: 1; border.color: MacStyle.panelEdge
        MacShadow { radius: 26; spread: 24; offsetY: 12; strength: 0.4 }
        MouseArea { anchors.fill: parent }
        Text { x: 24; y: 18; text: op.title; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13; font.weight: Font.Bold }
        Rectangle {
            x: 24; y: 44; width: parent.width - 48; height: 26; radius: 8; color: MacStyle.field
            TextInput { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } verticalAlignment: TextInput.AlignVCenter; clip: true; text: op.dir
                color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 12; selectionColor: MacStyle.accent
                onAccepted: op.go(text.replace(/^~/, op.home)) }
        }
        ListView {
            x: 24; y: 80; width: parent.width - 48; height: parent.height - 80 - 60; clip: true
            model: [{ name: "..", path: op.dir.substring(0, op.dir.lastIndexOf("/")) || "/", kind: "dir" }].concat(op.entries)
            delegate: Rectangle {
                required property var modelData; required property int index
                width: ListView.view.width; height: 26; radius: 6; color: ma.containsMouse ? MacStyle.capsuleHover : "transparent"
                MacIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; symbol: modelData.kind === "dir" ? "folder.fill" : "document"; size: 14
                          color: modelData.kind === "dir" ? MacStyle.accent : MacStyle.dim }
                Text { x: 32; width: parent.width - 40; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter
                       text: modelData.label || modelData.name; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true
                            onClicked: { if (modelData.kind === "dir") op.go(modelData.path); else { op.shown = false; op.chosen(modelData.path); } } }
            }
        }
        MacPush { anchors { right: parent.right; rightMargin: 24; bottom: parent.bottom; bottomMargin: 20 } text: "Cancel"; onClicked: op.shown = false }
    }
}
