import QtQuick

// A traced icon (white with alpha), for the two icons that are not in the public SF Symbols set.
Image {
    property real size: 24
    height: size
    width: size
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    sourceSize.height: Math.round(size * 3)
}
