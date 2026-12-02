import QtQuick
import QtQuick.Layouts
import "../../"

// An ordered list of widgets stored as an array in ~/.config/ishell/desktop.json (same keys as Astrax).
// Toggle to include, arrows to reorder; the order is the order shown on screen.
ColumnLayout {
    id: root
    property string section: ""
    property string key: ""
    property var catalog: []        // [{ key, title }]
    property var defaults: []
    spacing: 0
    readonly property var order: {
        const v = SrpSettings.get(root.section, root.key, root.defaults);
        return Array.isArray(v) ? v : root.defaults;
    }
    function moveItem(k, d) {
        const o = order.slice();
        const i = o.indexOf(k), j = i + d;
        if (i < 0 || j < 0 || j >= o.length) return;
        const t = o[i]; o[i] = o[j]; o[j] = t;
        SrpSettings.set(root.section, root.key, o);
    }
    function setIncluded(k, on) {
        const o = order.filter(x => x !== k);
        if (on) o.push(k);
        SrpSettings.set(root.section, root.key, o);
    }

    Repeater {
        model: root.catalog
        delegate: Item {
            id: line
            required property var modelData
            required property int index
            readonly property int pos: root.order.indexOf(modelData.key)
            Layout.fillWidth: true
            implicitHeight: Math.max(44, label.implicitHeight + 20)

            Column {
                id: label
                anchors { left: parent.left; leftMargin: 14; right: controls.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                Text { text: line.modelData.title; width: parent.width; elide: Text.ElideRight
                       color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
                Text { text: line.pos >= 0 ? I18n.tr("Position %1").arg(line.pos + 1) : I18n.tr("Not shown")
                       color: Pal.dim; font.family: Pal.font; font.pixelSize: 11 }
            }
            Row {
                id: controls
                spacing: 4
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                Text {
                    visible: line.pos >= 0; width: 22; horizontalAlignment: Text.AlignHCenter
                    text: "\u2191"; font.pixelSize: 15; font.family: Pal.font
                    color: line.pos > 0 ? Pal.text : Pal.dim
                    MouseArea { anchors.fill: parent; onClicked: root.moveItem(line.modelData.key, -1) }
                }
                Text {
                    visible: line.pos >= 0; width: 22; horizontalAlignment: Text.AlignHCenter
                    text: "\u2193"; font.pixelSize: 15; font.family: Pal.font
                    color: line.pos >= 0 && line.pos < root.order.length - 1 ? Pal.text : Pal.dim
                    MouseArea { anchors.fill: parent; onClicked: root.moveItem(line.modelData.key, 1) }
                }
                Toggle {
                    checked: line.pos >= 0
                    onToggled: v => root.setIncluded(line.modelData.key, v)
                }
            }
            Rectangle {
                visible: line.index < root.catalog.length - 1
                anchors { left: parent.left; leftMargin: 14; right: parent.right; bottom: parent.bottom }
                height: 1; color: Pal.separator
            }
        }
    }
}
