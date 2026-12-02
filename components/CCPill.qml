import QtQuick

// Expanded-view pill: 314 x 67, a disc with the icon, a title and a state.
Item {
    id: pill
    property string icon: ""
    property string title: ""
    property string sub: ""
    property bool on: false
    property color onColor: CC.blue
    property bool dim: false
    signal clicked()
    width: 314
    height: CC.u
    CCSurf { anchors.fill: parent; radius: height / 2 }
    Rectangle { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 39; height: 39; radius: 19.5; color: pill.on ? pill.onColor : Qt.rgba(1, 1, 1, 0.30) }
    CCIcon { visible: pill.icon !== ""; x: 14 + 19.5 - width / 2; anchors.verticalCenter: parent.verticalCenter; name: pill.icon; size: 20 }
    CCText { x: 62; y: 14; text: pill.title; font.pixelSize: 15; font.weight: Font.Medium; opacity: pill.dim ? 0.5 : 1 }
    CCText { x: 62; y: 34; text: pill.sub; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.6) }
    MouseArea { anchors.fill: parent; onClicked: pill.clicked() }
}
