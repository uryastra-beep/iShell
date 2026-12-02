import QtQuick

// One key of the iPhone's passcode pad: 78 pt glass disc, big digit, small letters under it. Pressed it fills white.
Item {
    id: k
    property string digit: "1"
    property string letters: ""
    property real s: 1
    property bool flash: false          // lit by the keyboard
    signal tapped()
    width: 78 * s
    height: 78 * s
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: ma.pressed || k.flash ? Qt.rgba(1, 1, 1, 0.82) : Qt.rgba(1, 1, 1, 0.25)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.16)
        Behavior on color { ColorAnimation { duration: ma.pressed || k.flash ? 40 : 280 } }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: (k.letters !== "" ? 12 : 21) * k.s
        text: k.digit
        color: ma.pressed || k.flash ? Qt.rgba(0, 0, 0, 0.78) : "white"
        font.family: "SF Pro Display"
        font.pixelSize: 36 * k.s
        font.weight: Font.Normal
    }
    Text {
        visible: k.letters !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: 52 * k.s
        text: k.letters
        color: ma.pressed || k.flash ? Qt.rgba(0, 0, 0, 0.7) : "white"
        font.family: "SF Pro Text"
        font.pixelSize: 9.5 * k.s
        font.weight: Font.Bold
        font.letterSpacing: 2 * k.s
    }
    MouseArea { id: ma; anchors.fill: parent; onClicked: k.tapped() }
}
