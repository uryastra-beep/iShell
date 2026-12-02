import QtQuick
import QtQuick.Effects
import "../"

// A menu-bar item: optional icon + optional text, with the macOS hover pill.
Item {
    id: btn
    property string text: ""
    property string glyph: ""
    property int glyphSize: 15
    property string svg: ""          // an SF Symbol from assets (path relative to the iShell root), tinted like the text
    property string img: ""
    property real svgW: 16
    property real svgH: 16
    property bool bold: false
    property bool active: false
    property color glyphColor: Theme.barFg
    signal clicked()
    signal hoverEntered()      // the pointer arrived (used to switch menus while one is open)

    implicitWidth: content.implicitWidth + 18          // macOS 27 kit: text + 9 padding on each side
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        radius: 12                                          // kit: the selection is a capsule
        color: area.pressed || btn.active ? Theme.barSel : area.containsMouse ? Theme.barHover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 6
        Image {   // a full-colour picture (not tinted), like the Siri orb
            visible: btn.img !== ""
            width: btn.svgW; height: btn.svgH
            anchors.verticalCenter: parent.verticalCenter
            source: btn.img !== "" ? Qt.resolvedUrl("../" + btn.img) : ""
            sourceSize: Qt.size(btn.svgW * 3, btn.svgH * 3); fillMode: Image.PreserveAspectFit; mipmap: true
        }
        Item {
            visible: btn.svg !== ""
            width: btn.svgW; height: btn.svgH
            anchors.verticalCenter: parent.verticalCenter
            Image {
                id: sImg
                anchors.fill: parent; visible: false
                source: btn.svg !== "" ? Qt.resolvedUrl("../" + btn.svg) : ""
                sourceSize: Qt.size(btn.svgW * 3, btn.svgH * 3); fillMode: Image.PreserveAspectFit
            }
            MultiEffect { anchors.fill: parent; source: sImg; colorization: 1.0; colorizationColor: btn.glyphColor }
        }
        Text {
            visible: btn.glyph !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: btn.glyph
            color: btn.glyphColor
            font.family: Theme.iconFont
            font.pixelSize: btn.glyphSize
        }
        Text {
            visible: btn.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: btn.text
            color: Theme.barFg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textSize
            font.weight: btn.bold ? Font.DemiBold : Font.Medium
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: btn.clicked()
        onContainsMouseChanged: if (containsMouse) btn.hoverEntered()
    }
}
