pragma Singleton
import QtQuick
QtObject {
    // Ported factual tokens from Juan Lara's MIT macOS 26 design kit.
    readonly property int bodySize:13
    readonly property int calloutSize:12
    readonly property int fieldRadius:5
    readonly property int controlRadius:6
    readonly property int fastDuration:120
    readonly property int duration:220
    readonly property color blueLight:"#007aff"
    readonly property color blueDark:"#0a84ff"
    function label(dark){return dark?Qt.rgba(1,1,1,0.85):Qt.rgba(0,0,0,0.85);}
    function secondary(dark){return dark?Qt.rgba(1,1,1,0.55):Qt.rgba(0,0,0,0.50);}
    function separator(dark){return dark?Qt.rgba(1,1,1,0.15):Qt.rgba(0,0,0,0.10);}
    function hover(dark){return dark?Qt.rgba(1,1,1,0.06):Qt.rgba(0,0,0,0.05);}
}
