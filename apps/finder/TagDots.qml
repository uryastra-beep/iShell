import QtQuick
import "../mac"

// The coloured dots of a file's tags (Finder shows them after the name): overlapping circles with a thin ring.
Item {
    id: td
    property var tags: []
    property real dot: 11
    readonly property var shown: (tags || []).filter(n => !!MacStyle.tagColor(n)).slice(0, 4)
    visible: shown.length > 0
    width: shown.length ? dot + (shown.length - 1) * (dot * 0.55) : 0; height: dot
    Repeater {
        model: td.shown
        delegate: Rectangle {
            required property string modelData
            required property int index
            x: index * td.dot * 0.55; width: td.dot; height: td.dot; radius: td.dot / 2
            color: MacStyle.tagColor(modelData)
            border.width: 1; border.color: MacStyle.dark ? "#2b2b2d" : "#ffffff"
        }
    }
}
