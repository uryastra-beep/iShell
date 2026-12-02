import QtQuick
import "../mac"
import "../../"

// Inline rename box (Finder edits the name in place): the name without extension is selected, Return commits, Esc cancels.
Rectangle {
    id: r
    property string name: ""
    property bool centered: false
    signal commit(string newName)
    signal cancel()
    height: centered ? 38 : 22; radius: 4
    color: MacStyle.dark ? "#1e1e1e" : "#ffffff"
    border.width: 2; border.color: MacStyle.accent
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 4; rightMargin: 4; topMargin: 1 }
        text: r.name
        color: MacStyle.text; font.family: Theme.fontFamily; font.pixelSize: r.centered ? 12 : 13
        horizontalAlignment: r.centered ? TextInput.AlignHCenter : TextInput.AlignLeft
        verticalAlignment: TextInput.AlignVCenter
        wrapMode: r.centered ? TextInput.Wrap : TextInput.NoWrap
        selectionColor: MacStyle.accent; selectedTextColor: "white"
        clip: true
        property bool done: false
        Component.onCompleted: {
            forceActiveFocus();
            const dot = r.name.lastIndexOf(".");
            select(0, dot > 0 ? dot : r.name.length);
        }
        onAccepted: { if (done) return; done = true; r.commit(text.trim()); }
        Keys.onEscapePressed: { done = true; r.cancel(); }
        onActiveFocusChanged: if (!activeFocus && !done) { done = true; r.commit(text.trim()); }
    }
}
