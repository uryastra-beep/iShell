import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"
Popup {
    id: pad
    popupType: Popup.Item
    property var strokes: []
    property color ink: "#202022"
    property real penWidth: 3
    property bool erasing: false
    signal saveRequested()
    signal saved(string url)
    width: Math.min(parent.width - 48, 800); height: Math.min(parent.height - 48, 600)
    anchors.centerIn: parent
    modal: true; focus: true; padding: 12
    background: Rectangle { radius: 20; color: NotesStyle.toolbar; border.color: NotesStyle.line }
    onOpened: { strokes = []; drawing.requestPaint(); }
    function saveTo(path, url) {
        if (drawing.save(path)) { saved(url); close(); }
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Label { text: "Dibujo"; color: NotesStyle.text; font.family: Theme.fontFamily; font.pixelSize: 17; font.bold: true; Layout.fillWidth: true }
            NotesButton { symbol: "arrow.uturn.backward"; text: "Deshacer trazo"; enabled: pad.strokes.length > 0; onClicked: { pad.strokes = pad.strokes.slice(0,-1); drawing.requestPaint(); } }
            NotesButton { symbol: "xmark"; text: "Cancelar dibujo"; onClicked: pad.close() }
            NotesButton { caption: "Listo"; text: "Insertar dibujo"; ink: NotesStyle.accent; onClicked: pad.saveRequested() }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; color: "#fafaf8"; radius: 12; clip: true
            Canvas {
                id: drawing; anchors.fill: parent
                onPaint: {
                    const c = getContext("2d"); c.clearRect(0,0,width,height);
                    c.fillStyle = "#fafaf8"; c.fillRect(0,0,width,height);
                    for (const line of pad.strokes) {
                        c.strokeStyle = line.color; c.lineWidth = line.size; c.lineCap = "round"; c.lineJoin = "round";
                        c.beginPath();
                        for (let i=0;i<line.points.length;i++) { const p=line.points[i]; if (!i)c.moveTo(p.x*width,p.y*height);else c.lineTo(p.x*width,p.y*height); }
                        c.stroke();
                    }
                }
                MouseArea {
                    anchors.fill: parent; preventStealing: true
                    onPressed: m => {
                        pad.strokes = pad.strokes.concat([{color: pad.erasing ? "#fafaf8" : String(pad.ink),size:pad.erasing ? 24 : pad.penWidth,points:[{x:m.x/width,y:m.y/height}]}]); drawing.requestPaint();
                    }
                    onPositionChanged: m => { if (!pressed)return; const line=pad.strokes[pad.strokes.length-1];line.points.push({x:m.x/width,y:m.y/height});drawing.requestPaint(); }
                }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter; spacing: 10
            Repeater {
                model: ["#202022","#e4423b","#e8ad20","#47a447","#2788dd","#a94cdb"]
                delegate: AbstractButton {
                    required property string modelData
                    implicitWidth: 28; implicitHeight: 28; Accessible.name: "Color " + modelData
                    background: Rectangle { radius: 14; color: parent.modelData; border.width: pad.ink == parent.modelData && !pad.erasing ? 3 : 0; border.color: NotesStyle.text }
                    onClicked: { pad.ink=modelData;pad.erasing=false; }
                }
            }
            NotesButton { caption: "Fino"; text: "Trazo fino"; selected: pad.penWidth===3 && !pad.erasing; onClicked: {pad.penWidth=3;pad.erasing=false;} }
            NotesButton { caption: "Grueso"; text: "Trazo grueso"; selected: pad.penWidth===9 && !pad.erasing; onClicked: {pad.penWidth=9;pad.erasing=false;} }
            NotesButton { caption: "Borrador"; text: "Borrador"; selected: pad.erasing; onClicked: pad.erasing = !pad.erasing }
        }
    }
}
