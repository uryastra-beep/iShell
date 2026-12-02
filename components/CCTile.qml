import QtQuick

// Expanded-view tile: 148 square with a disc, a title and a state with the up/down chevron (opens a menu).
Item {
    id: tile
    property string icon: ""
    property url maskSrc: ""
    property string title: ""
    property string sub: ""
    property bool on: false
    property color onColor: CC.blue
    signal clicked()
    signal menu()
    width: 147.6
    height: 148
    CCSurf { anchors.fill: parent; radius: 26 }
    Rectangle { x: 13.5; y: 13.5; width: 39.5; height: 39.5; radius: 19.75; color: tile.on ? tile.onColor : Qt.rgba(1, 1, 1, 0.30) }
    CCIcon { visible: tile.icon !== ""; x: 13.5 + 19.75 - width / 2; y: 13.5 + 19.75 - height / 2; name: tile.icon; size: 20 }
    CCMask { visible: tile.maskSrc != ""; x: 13.5 + 19.75 - width / 2; y: 13.5 + 19.75 - height / 2; source: tile.maskSrc; size: 22 }
    CCText { x: 17; y: 94; width: parent.width - 28; text: tile.title; font.pixelSize: 15; font.weight: Font.Medium }
    Row {
        x: 17
        y: 113
        spacing: 3
        CCText { text: tile.sub; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.6); width: Math.min(implicitWidth, tile.width - 44) }
        CCIcon { anchors.verticalCenter: parent.verticalCenter; name: "chevron.up.chevron.down"; size: 11; opacity: 0.7 }
    }
    MouseArea { anchors.fill: parent; onClicked: tile.clicked(); onPressAndHold: tile.menu() }
    MouseArea { x: 0; y: 88; width: parent.width; height: parent.height - 88; onClicked: tile.menu() }
}
