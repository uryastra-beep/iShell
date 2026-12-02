import QtQuick
import "../"

// A one-line field drawn in the card's own style (Fill background); Enter submits, Esc or clicking away closes it.
Rectangle {
    id: r
    property var card
    property string placeholder: ""
    property bool secret: false
    signal submitted(string text)
    height: 30
    radius: 9
    color: card ? card.fill : "#2c2c2e"
    visible: false
    function open(t) { ti.text = t || ""; visible = true; ti.forceActiveFocus(); ti.selectAll(); }
    TextInput {
        id: ti
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        verticalAlignment: TextInput.AlignVCenter
        color: r.card ? r.card.fg : "white"
        font.family: Theme.fontFamily; font.pixelSize: 13
        clip: true; selectByMouse: true
        echoMode: r.secret ? TextInput.Password : TextInput.Normal
        onAccepted: { r.visible = false; r.submitted(text); }
        Keys.onEscapePressed: r.visible = false
        onActiveFocusChanged: if (!activeFocus) r.visible = false
        Text {
            visible: !ti.text
            text: r.placeholder
            color: r.card ? r.card.fg2 : "gray"
            font.family: Theme.fontFamily; font.pixelSize: 13
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
