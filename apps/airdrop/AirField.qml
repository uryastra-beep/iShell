import QtQuick
import "../mac"

// search: pill that grows on focus / with text. Otherwise a plain input (settings, IP).
Rectangle {
    id: f
    property bool search: true
    property alias text: input.text
    property string placeholder: ""
    property bool alignRight: false
    property bool mono: false
    property int maxLength: 40
    readonly property bool focused: input.activeFocus
    signal accepted()
    signal edited()
    function focusInput() { input.forceActiveFocus(); }
    height: search ? 32 : 34
    width: search ? ((focused || input.text !== "") ? 232 : 168) : 200
    radius: search ? 7 : 10
    color: search ? AirStyle.glass : AirStyle.hover
    border.width: focused ? 1 : 0
    border.color: AirStyle.accent
    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Rectangle { visible: f.focused; anchors.fill: parent; anchors.margins: -3; radius: f.radius + 3; color: "transparent"; border.width: 3; border.color: Qt.rgba(90 / 255, 154 / 255, 248 / 255, 0.18) }
    MacIcon { visible: f.search; x: 12; anchors.verticalCenter: parent.verticalCenter; symbol: "magnifyingglass"; size: 15; color: AirStyle.dim }
    TextInput {
        id: input
        anchors { left: parent.left; right: clr.visible ? clr.left : parent.right; leftMargin: f.search ? 35 : 12; rightMargin: 12; verticalCenter: parent.verticalCenter }
        color: AirStyle.text; selectionColor: Qt.rgba(90 / 255, 154 / 255, 248 / 255, 0.4)
        font.family: f.mono ? "monospace" : AirStyle.font; font.pixelSize: AirStyle.tMd
        horizontalAlignment: f.alignRight ? TextInput.AlignRight : TextInput.AlignLeft
        maximumLength: f.maxLength; clip: true; selectByMouse: true
        onTextEdited: f.edited()
        onAccepted: f.accepted()
        Text { visible: input.text === ""; anchors.fill: parent; verticalAlignment: Text.AlignVCenter; text: f.placeholder; color: AirStyle.faint; font: input.font; horizontalAlignment: input.horizontalAlignment }
    }
    Item {
        id: clr
        visible: f.search && input.text !== ""
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        width: 20; height: 20
        MacIcon { anchors.centerIn: parent; symbol: "xmark"; size: 11; color: AirStyle.dim }
        MouseArea { anchors.fill: parent; onClicked: { input.text = ""; f.edited(); } }
    }
}
