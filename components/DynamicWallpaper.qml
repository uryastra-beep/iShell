pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

// Two reusable slots: keep the outgoing image decoded while the incoming one loads.
// Empty slots release their source; cache:false avoids retaining all four aerials.
Item {
    id: root
    required property var phase
    property int imageWidth: 0
    property int fillMode: Image.PreserveAspectCrop
    property int incomingSlot: 0
    readonly property var incoming: incomingSlot === 0 ? first : second
    readonly property var outgoing: incomingSlot === 0 ? second : first

    function url(file) {
        return file ? "file://" + Quickshell.shellPath("assets/wallpapers/" + file) : "";
    }
    function updateImages() {
        const current = url(phase.current);
        const previous = url(phase.previous);
        // Reuse an already decoded phase instead of reloading it at blend completion.
        if (first.source.toString() === current) incomingSlot = 0;
        else if (second.source.toString() === current) incomingSlot = 1;
        else incomingSlot = first.source.toString() === previous ? 1 : 0;
        outgoing.source = previous;
        incoming.source = current;
    }
    onPhaseChanged: if (completed) updateImages()
    property bool completed: false
    Component.onCompleted: { completed = true; updateImages(); }

    component Slot: Image {
        anchors.fill: parent
        asynchronous: true
        cache: false
        smooth: true
        sourceSize.width: root.imageWidth
        fillMode: root.fillMode
        z: this === root.incoming ? 1 : 0
        // Hold the outgoing picture until the incoming decode is ready.
        opacity: this !== root.incoming ? 1 : (status !== Image.Ready ? 0
            : root.phase.previous !== "" && root.outgoing.status === Image.Ready ? root.phase.mix : 1)
    }
    Slot { id: first }
    Slot { id: second }
}
