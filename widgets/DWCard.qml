import QtQuick
import "../"

// Base of every desktop widget: Apple's card (22 px corners) in Dark, Light or Vibrant, with the exact
// palette of whoissaaif/desk-widgets (MIT). Children lay out in points from the card's top-left, like the original.
// Sizes: small 170x170, medium 364x170, large 364x382. Vibrant = the wallpaper blurred behind (the compositor does the blur) and white content.
Item {
    id: c
    property string look: "dark"           // dark | light | vibrant
    property var cfg: ({})                 // this widget's saved settings
    property string wid: ""
    property bool editing: false
    property bool plain: false             // the widget paints its own card (Weather sky, Photo Frame)
    signal saveCfg(string key, var value)
    default property alias content: holder.data
    function cv(k, d) { return cfg && cfg[k] !== undefined ? cfg[k] : d; }

    readonly property bool vib: look === "vibrant"
    readonly property bool dk: look !== "light"
    readonly property color bg: vib ? Qt.rgba(0.16, 0.18, 0.2, 0.34) : dk ? "#1c1c1e" : "#ffffff"
    readonly property color fg: dk || vib ? "#ffffff" : "#000000"
    readonly property color fg2: vib ? Qt.rgba(1, 1, 1, 0.686) : dk ? "#98989f" : "#6e6e73"
    readonly property color fill: vib ? Qt.rgba(1, 1, 1, 0.157) : dk ? "#2c2c2e" : "#f2f2f7"
    readonly property color sep: vib ? Qt.rgba(1, 1, 1, 0.216) : dk ? "#38383a" : "#e5e5ea"
    readonly property color red: vib ? "#ffffff" : dk ? "#ff453a" : "#ff3b30"
    readonly property color orange: vib ? "#ffffff" : dk ? "#ff9f0a" : "#ff9500"
    readonly property color yellow: vib ? "#ffffff" : dk ? "#ffd60a" : "#ffcc00"
    readonly property color green: vib ? "#ffffff" : dk ? "#30d158" : "#34c759"
    readonly property color blue: vib ? "#ffffff" : dk ? "#0a84ff" : "#007aff"
    readonly property color purple: vib ? "#ffffff" : dk ? "#bf5af2" : "#af52de"
    readonly property color onAccent: vib ? "#2a3b42" : "#ffffff"

    Rectangle {
        anchors.fill: parent
        visible: !c.plain
        radius: 22
        color: c.bg
        border.width: c.vib ? 1 : 0
        border.color: Qt.rgba(1, 1, 1, 0.235)
    }
    Item { id: holder; anchors.fill: parent }
}
