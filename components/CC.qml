pragma Singleton
import QtQuick

// Control Center constants (measured from the iPhone recordings, units are points).
QtObject {
    readonly property real u: 67              // round button
    readonly property real pitch: 82.4        // column / row pitch
    readonly property color off: Qt.rgba(1, 1, 1, 0.26)
    readonly property color blue: "#1687ff"
    readonly property color green: "#3bc459"
    readonly property color fill: "#f9f9f9"
    function sf(name) { return Qt.resolvedUrl("../assets/sf/" + name + ".svg"); }
}
