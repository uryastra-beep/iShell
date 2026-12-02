import QtQuick
import QtQuick.Controls
Slider {
    id: s
    implicitWidth: 100
    implicitHeight: 32
    padding: 8
    from: 0; to: 1
    background: Rectangle {
        x: s.leftPadding; y: (s.height - height) / 2
        width: s.availableWidth; height: 3; radius: 2; color: PhotoStyle.line
        Rectangle { width: s.visualPosition * parent.width; height: parent.height; radius: 2; color: PhotoStyle.secondary }
    }
    handle: Rectangle {
        x: s.leftPadding + s.visualPosition * (s.availableWidth - width)
        y: (s.height - height) / 2
        width: 14; height: 14; radius: 7
        color: s.pressed ? PhotoStyle.selection : "#f8f8f8"
        border.width: s.activeFocus ? 2 : 1
        border.color: s.activeFocus ? PhotoStyle.accent : PhotoStyle.line
    }
}
