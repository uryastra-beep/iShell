import QtQuick
import "../"

// Notes (small): click and type straight on the card. The first line is the title, "- " starts a bullet.
// Click away or press Esc to save.
DWCard {
    id: w
    readonly property string note: cv("text", "")
    property bool editingNote: false

    // the note glyph
    Rectangle { x: 16; y: 17; width: 12; height: 12; radius: 3; color: w.yellow
        Column { anchors.centerIn: parent; spacing: 2
            Rectangle { width: 6; height: 1.2; color: w.onAccent } Rectangle { width: 6; height: 1.2; color: w.onAccent } Rectangle { width: 4; height: 1.2; color: w.onAccent } } }
    DWText { x: 33; y: 15; text: "Notes"; kind: "semibold"; font.pixelSize: 13; color: w.yellow }

    readonly property var lines: note.split("\n")
    Item {
        visible: !w.editingNote
        x: 16; y: 38; width: w.width - 32; height: w.height - 38 - 18
        clip: true
        DWText { visible: w.note.trim() === ""; y: 2; width: parent.width; text: "Click to write…"; color: w.fg2 }
        DWText { visible: w.note.trim() !== ""; width: parent.width; text: w.lines[0]; kind: "bold"; font.pixelSize: 15; color: w.fg }
        Column {
            y: 22; width: parent.width
            Repeater {
                model: w.lines.slice(1)
                delegate: DWText {
                    required property string modelData
                    width: parent.width; height: 18
                    leftPadding: modelData.indexOf("- ") === 0 ? 4 : 0
                    text: modelData.indexOf("- ") === 0 ? "• " + modelData.slice(2) : modelData
                    color: w.fg2
                }
            }
        }
    }
    MouseArea { anchors.fill: parent; visible: !w.editingNote; cursorShape: Qt.IBeamCursor
        onClicked: { w.editingNote = true; edit.text = w.note; edit.forceActiveFocus(); edit.cursorPosition = edit.length; } }
    TextEdit {
        id: edit
        visible: w.editingNote
        x: 16; y: 38; width: w.width - 32; height: w.height - 38 - 18
        clip: true
        color: w.fg; selectionColor: w.blue; selectedTextColor: "white"
        font.family: Theme.fontFamily; font.pixelSize: 13
        wrapMode: TextEdit.Wrap
        selectByMouse: true
        function done() { if (w.editingNote) { w.editingNote = false; if (text !== w.note) w.saveCfg("text", text); } }
        Keys.onEscapePressed: { done(); focus = false; }
        onActiveFocusChanged: if (!activeFocus) done()
    }
}
