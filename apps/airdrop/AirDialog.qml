import QtQuick

// Centered sheet over a scrim. Confirm mode: title, text, Cancel + confirm (danger). Input mode: a field + one full-width primary button.
Item {
    id: d
    property bool open: false
    property string title: ""
    property string text: ""
    property string confirmLabel: "Aceptar"
    property bool danger: true
    property bool input: false
    property string placeholder: ""
    property bool busy: false
    property string value: ""
    signal confirmed(string value)
    signal cancelled()
    anchors.fill: parent
    visible: opacity > 0
    opacity: open ? 1 : 0
    z: 300
    Behavior on opacity { NumberAnimation { duration: 200 } }
    onOpenChanged: if (open) { field.text = ""; if (input) field.focusInput(); }
    Rectangle { anchors.fill: parent; color: Qt.rgba(6 / 255, 8 / 255, 12 / 255, 0.55); MouseArea { anchors.fill: parent; onClicked: d.cancelled() } }
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 320; height: body.height + 48; radius: 10
        color: AirStyle.popup; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.1)
        scale: d.open ? 1 : 0.97
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Column {
            id: body
            x: 24; y: 24; width: parent.width - 48; spacing: 8
            Text { width: parent.width - 24; text: d.title; wrapMode: Text.Wrap; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.DemiBold }
            Text { width: parent.width; text: d.text; wrapMode: Text.Wrap; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd; bottomPadding: 4 }
            AirField { id: field; visible: d.input; search: false; mono: true; width: parent.width; placeholder: d.placeholder; maxLength: 15; onAccepted: d.confirmed(text) }
            Item {
                visible: !d.input; width: parent.width; height: 34
                AirBtn { x: 0; width: (parent.width - 8) / 2; height: 34; text: "Cancelar"; onClicked: d.cancelled() }
                AirBtn { x: (parent.width + 8) / 2; width: (parent.width - 8) / 2; height: 34; kind: d.danger ? "danger" : "primary"; text: d.confirmLabel; onClicked: d.confirmed("") }
            }
            AirBtn { visible: d.input; width: parent.width; height: 34; kind: "primary"; text: d.confirmLabel; busy: d.busy
                enabled2: /^\d{1,3}(\.\d{1,3}){3}$/.test(field.text.trim()); onClicked: d.confirmed(field.text.trim()) }
        }
        Item {
            x: parent.width - 36; y: 8; width: 28; height: 28
            Text { anchors.centerIn: parent; text: "✕"; color: AirStyle.faint; font.pixelSize: 13 }
            MouseArea { anchors.fill: parent; onClicked: d.cancelled() }
        }
    }
    Keys.onEscapePressed: d.cancelled()
}
