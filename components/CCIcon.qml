import QtQuick

// An Apple SF Symbol (SVG from assets/sf), white unless the file is a coloured copy.
// `size` is the box the symbol fits in (its longest side), like the glyph sizes measured on the iPhone.
Image {
    property string name: ""
    property real size: 24
    source: name !== "" ? CC.sf(name) : ""
    sourceSize: Qt.size(Math.round(size * 2), Math.round(size * 2))
    width: size
    height: size
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
}
