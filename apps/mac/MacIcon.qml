import QtQuick
import QtQuick.Controls.impl as Impl
import "."

// Real SF Symbol (assets/sf/*.svg, white glyph) tinted with `color`.
Impl.IconImage {
    property string symbol: ""
    property real size: 15
    width: size; height: size
    source: symbol ? MacStyle.sym(symbol) : ""
    sourceSize: Qt.size(size * 2.5, size * 2.5)
    fillMode: Image.PreserveAspectFit
    color: MacStyle.icon
}
