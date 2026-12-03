import QtQuick
import "../mac"
import "Fmt.js" as Fmt

// Received files: search, type filter, day groups, hover actions, multi-select with bulk bar. Skeleton while loading.
Item {
    id: v
    property var app
    property string query: ""
    property string filter: "all"
    property bool selecting: false
    property var selected: ({})
    property var confirming: []
    readonly property var filters: [{ value: "all", label: "Todo" }, { value: "media", label: "Fotos" }, { value: "docs", label: "Docs" }, { value: "other", label: "Otros" }]
    readonly property var shown: app.files.filter(f => (filter === "all" || Fmt.bucket(f) === filter) && (!query || (f.name + " " + f.alias).toLowerCase().indexOf(query.toLowerCase()) >= 0))
    readonly property var rows: {
        const out = []; let last = "";
        for (const f of shown) { const l = Fmt.dayLabel(f.ts); if (l !== last) { out.push({ day: l }); last = l; } out.push({ f: f }); }
        return out;
    }
    readonly property var picked: Object.keys(selected).filter(p => selected[p])
    function setSel(p, on) { const m = Object.assign({}, selected); if (on) m[p] = true; else delete m[p]; selected = m; }
    function toggleSelect() { selecting = !selecting; if (!selecting) selected = ({}); }
    function run(action, paths, dest) {
        app.fileAction(action, paths, dest, () => {
            if (action === "copy") app.toast(paths.length === 1 ? "Archivo copiado" : paths.length + " archivos copiados", "Pégalos en cualquier app o carpeta", "ok");
            if (action === "trash") app.toast(paths.length === 1 ? "Movido a la Papelera" : paths.length + " archivos movidos a la Papelera", "", "ok");
            if (action === "move") app.toast("Archivos movidos", (dest || "").split("/").pop(), "ok");
            if (action === "trash" || action === "move") { selected = ({}); app.refreshFiles(); }
        });
    }

    Rectangle { anchors.fill: parent; color: AirStyle.bg }

    Rectangle {   // toolbar row
        id: head
        width: parent.width; height: 50; color: AirStyle.bg
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: AirStyle.sep }
        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 16
            AirField { id: search; placeholder: "Buscar archivos"; onEdited: v.query = text }
            AirSeg { width: 262; options: v.filters; value: v.filter; tip: "Filtrar por tipo"; onPicked: x => v.filter = x }
            AirBtn { kind: v.selecting ? "primary" : "secondary"; text: v.selecting ? "Listo" : "Seleccionar"; onClicked: v.toggleSelect() }
        }
    }

    Column {   // skeleton while the first load runs
        visible: !app.loadedFiles
        x: 16; y: head.height + 24; width: parent.width - 32; spacing: 12
        Repeater {
            model: 6
            delegate: Row {
                spacing: 12
                Rectangle { width: 44; height: 44; radius: 10; color: AirStyle.raised; SequentialAnimation on opacity { loops: Animation.Infinite; NumberAnimation { to: 0.45; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
                Column { spacing: 8; topPadding: 6
                    Rectangle { width: 220; height: 13; radius: 4; color: AirStyle.raised }
                    Rectangle { width: 140; height: 11; radius: 4; color: AirStyle.raised } }
            }
        }
    }

    ListView {
        id: list
        visible: app.loadedFiles && v.shown.length > 0
        x: 0; y: head.height; width: parent.width; height: parent.height - head.height
        clip: true; model: v.rows; topMargin: 8; bottomMargin: 48; boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: row
            required property var modelData
            readonly property bool isDay: modelData.day !== undefined
            readonly property var f: modelData.f
            width: list.width; height: isDay ? 30 : 60
            Text { visible: row.isDay; x: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: row.modelData.day || ""; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs; font.weight: Font.DemiBold }
            Rectangle {
                visible: !row.isDay
                x: 16; y: 0; width: parent.width - 32; height: 56; radius: 8
                color: v.selected[row.f ? row.f.path : ""] ? Qt.rgba(90 / 255, 154 / 255, 248 / 255, 0.18) : (rma.containsMouse ? AirStyle.hover : "transparent")
                border.width: v.selected[row.f ? row.f.path : ""] || rma.containsMouse ? 1 : 0
                border.color: v.selected[row.f ? row.f.path : ""] ? Qt.rgba(90 / 255, 154 / 255, 248 / 255, 0.3) : AirStyle.line
                MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; onClicked: if (v.selecting) v.setSel(row.f.path, !v.selected[row.f.path]) }
                AirThumb { x: 8; y: 6; file: row.f || ({}); size: 44
                    AirCheck { visible: v.selecting; x: -6; y: -6; checked: !!v.selected[row.f ? row.f.path : ""]; tip: "Seleccionar " + (row.f ? row.f.name : ""); onToggled: on => v.setSel(row.f.path, on) } }
                Column {
                    x: 64; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 64 - badge.width - acts.width - 24
                    Text { width: parent.width; text: row.f ? row.f.name : ""; elide: Text.ElideRight; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.Medium }
                    Text { width: parent.width; elide: Text.ElideRight; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm
                        text: row.f ? ((row.f.alias || "Sin remitente") + " · " + Fmt.size(row.f.size) + " · " + Fmt.ago(row.f.ts)) : "" }
                }
                AirBadge {
                    id: badge
                    visible: !!row.f && row.f.days_left !== null && row.f.days_left <= 7
                    anchors { right: acts.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    tone: row.f && row.f.days_left <= 2 ? "red" : "yellow"
                    text: row.f ? (row.f.days_left === 0 ? "Se borra hoy" : "Se borra en " + row.f.days_left + " d") : ""
                }
                Row {
                    id: acts
                    visible: !v.selecting
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    opacity: rma.containsMouse || acts.hovered ? 1 : 0
                    property bool hovered: false
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    spacing: 2
                    AirTool { symbol: "document.on.document"; iconSize: 16; implicitHeight: 32; tip: "Copiar"; onClicked: v.run("copy", [row.f.path]) }
                    AirTool { symbol: "arrow.up.forward.app"; iconSize: 16; implicitHeight: 32; tip: "Abrir"; onClicked: v.run("open", [row.f.path]) }
                    AirTool { symbol: "folder"; iconSize: 16; implicitHeight: 32; tip: "Mostrar en la carpeta"; onClicked: v.run("reveal", [row.f.path]) }
                    AirTool { symbol: "folder.badge.plus"; iconSize: 16; implicitHeight: 32; tip: "Mover a…"; onClicked: v.app.moveTo([row.f.path], d => v.run("move", [row.f.path], d)) }
                    AirTool { symbol: "trash"; iconSize: 16; implicitHeight: 32; danger: true; tip: "Eliminar"; onClicked: v.confirming = [row.f.path] }
                    HoverHandler { onHoveredChanged: acts.hovered = hovered }
                }
            }
        }
    }

    AirEmpty {
        visible: app.loadedFiles && app.files.length === 0
        anchors.topMargin: head.height; title: "Aún no has recibido nada"; text: "Lo que te manden desde un iPhone u otro equipo con LocalSend aparecerá aquí."
        AirMark { anchors.horizontalCenter: parent.horizontalCenter; size: 44; color: AirStyle.faint }
    }
    AirEmpty {
        visible: app.loadedFiles && app.files.length > 0 && v.shown.length === 0
        anchors.topMargin: head.height; title: "Sin resultados"; text: "Prueba con otro nombre o cambia el filtro."
        MacIcon { anchors.horizontalCenter: parent.horizontalCenter; symbol: "magnifyingglass"; size: 40; color: AirStyle.faint }
    }

    Rectangle {   // bulk bar
        visible: v.picked.length > 0
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
        height: 46; width: bulk.width + 24; radius: 7; color: "#3a3a3c"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
        Row {
            id: bulk; anchors.centerIn: parent; spacing: 12
            Text { anchors.verticalCenter: parent.verticalCenter; text: v.picked.length + (v.picked.length === 1 ? " seleccionado" : " seleccionados"); color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd; font.weight: Font.Medium }
            AirBtn { compact: true; implicitHeight: 30; text: "Copiar"; onClicked: v.run("copy", v.picked) }
            AirBtn { compact: true; implicitHeight: 30; text: "Mover a…"; onClicked: v.app.moveTo(v.picked, d => v.run("move", v.picked, d)) }
            AirBtn { compact: true; implicitHeight: 30; kind: "danger"; text: "Eliminar"; onClicked: v.confirming = v.picked }
            AirTool { symbol: "xmark"; iconSize: 13; tip: "Cancelar selección"; onClicked: v.selected = ({}) }
        }
    }

    AirDialog {
        open: v.confirming.length > 0
        title: v.confirming.length === 1 ? "¿Eliminar este archivo?" : "¿Eliminar " + v.confirming.length + " archivos?"
        text: "Se mueven a la Papelera. Puedes recuperarlos desde ahí."
        confirmLabel: "Eliminar"
        onCancelled: v.confirming = []
        onConfirmed: { const p = v.confirming; v.confirming = []; v.run("trash", p); }
    }
}
