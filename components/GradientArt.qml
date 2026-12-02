import QtQuick
import "Wallpapers.js" as Wallpapers

// A built-in wallpaper: a three-stop gradient with two soft light blobs for depth.
Rectangle {
    id: art
    property string artId: "lavender"
    readonly property var def: Wallpapers.find(artId) || Wallpapers.builtin[0]
    clip: true
    gradient: Gradient {
        GradientStop { position: 0.0; color: art.def.c0 }
        GradientStop { position: 0.55; color: art.def.c1 }
        GradientStop { position: 1.0; color: art.def.c2 }
    }
    Rectangle {
        x: parent.width * 0.45; y: parent.height * 0.35
        width: parent.width * 0.9; height: parent.width * 0.9; radius: width / 2
        color: art.def.blob; opacity: 0.20
    }
    Rectangle {
        x: -parent.width * 0.25; y: parent.height * 0.55
        width: parent.width * 0.8; height: parent.width * 0.8; radius: width / 2
        color: art.def.c2; opacity: 0.18
    }
}
