import QtQuick
import "../"

// Text at the card's type scale (sizes are pixels, as in the original): weight "regular", "semibold", "light" or "bold".
Text {
    property string kind: "regular"
    font.family: Theme.fontFamily
    font.pixelSize: 13
    font.weight: kind === "bold" ? Font.Bold : kind === "semibold" ? Font.DemiBold : kind === "light" ? Font.Light : Font.Normal
    elide: Text.ElideRight
    maximumLineCount: 1
    textFormat: Text.PlainText
}
