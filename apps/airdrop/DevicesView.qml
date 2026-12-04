import QtQuick
import "../mac"
import "Fmt.js" as Fmt

// Known devices: priority, near, offline, blocked. Star = priority, menu = block / forget.
Item {
    id: v
    property var app
    property var forgetting: null
    readonly property var all: app.st ? app.st.devices : []
    readonly property var sections: [
        { title: "Priorizados", note: "Se aceptan primero cuando varios dispositivos envían a la vez.", list: all.filter(d => d.priority && !d.blocked) },
        { title: "Cerca", note: "", list: all.filter(d => d.online && !d.priority && !d.blocked) },
        { title: "Sin conexión", note: "", list: all.filter(d => !d.online && !d.priority && !d.blocked) },
        { title: "Bloqueados", note: "Todo lo que envíen se rechaza automáticamente.", list: all.filter(d => d.blocked) }
    ].filter(s => s.list.length)
    // same as the radar: the rows array must keep its identity while nothing visible changed, or every row (and avatar) is rebuilt on each poll
    readonly property var rawRows: {
        const out = [];
        for (const s of sections) { out.push({ head: s.title, note: s.note }); for (const d of s.list) out.push({ d: d }); }
        return out;
    }
    property var rows: []
    property string rowSig: "\u0000"
    onRawRowsChanged: syncRows()
    Component.onCompleted: syncRows()
    function syncRows() {
        const sig = rawRows.map(r => r.head ? "#" + r.head : [r.d.fp, r.d.alias, r.d.model, r.d.type, r.d.online, r.d.priority, r.d.blocked, r.d.ip, r.d.online ? 0 : Math.floor((r.d.seen || 0) / 60)].join("|")).join(";");
        if (sig !== rowSig) { rowSig = sig; rows = rawRows; }
    }
    function sub(d) { return [d.model || (d.type === "mobile" ? "Móvil" : d.type), d.online ? d.ip : (d.seen ? "visto " + Fmt.ago(d.seen) : "")].filter(x => x).join(" · "); }
    function act(d, a) {
        const msg = ({ priority: ["Dispositivo priorizado", d.alias + " se acepta primero"], unpriority: ["Prioridad quitada", d.alias], block: ["Dispositivo bloqueado", "Se rechaza todo lo que envíe " + d.alias],
            unblock: ["Dispositivo desbloqueado", d.alias], forget: ["Dispositivo olvidado", d.alias] })[a];
        app.deviceAction(d.fp, a, msg);
    }

    Rectangle { anchors.fill: parent; color: AirStyle.bg }

    Column {   // skeleton
        visible: !app.st
        x: 16; y: 24; width: parent.width - 32; spacing: 16
        Repeater { model: 4; delegate: Row { spacing: 12
            Rectangle { width: 40; height: 40; radius: 20; color: AirStyle.raised; SequentialAnimation on opacity { loops: Animation.Infinite; NumberAnimation { to: 0.45; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
            Column { spacing: 8; topPadding: 4; Rectangle { width: 200; height: 13; radius: 4; color: AirStyle.raised } Rectangle { width: 120; height: 11; radius: 4; color: AirStyle.raised } } } }
    }

    ListView {
        id: list
        visible: app.st !== null && v.all.length > 0
        anchors.fill: parent; clip: true; model: v.rows; topMargin: 8; bottomMargin: 24; boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: row
            required property var modelData
            readonly property bool isHead: modelData.head !== undefined
            readonly property var d: modelData.d
            width: list.width; height: isHead ? (modelData.note ? 46 : 32) : 56
            Column {
                visible: row.isHead; x: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; width: parent.width - 48; spacing: 2
                Text { text: row.modelData.head || ""; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs; font.weight: Font.DemiBold }
                Text { visible: !!row.modelData.note; width: parent.width; text: row.modelData.note || ""; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm }
            }
            Rectangle {
                visible: !row.isHead
                x: 16; width: parent.width - 32; height: 56; radius: 8
                color: rma.containsMouse ? AirStyle.hover : "transparent"
                MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true }
                AirAvatar { x: 8; y: 8; size: 40; device: row.d || ({}); photoUrl: row.d ? v.app.photoUrl(row.d) : "" }
                Column {
                    x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60 - 190
                    Text { width: parent.width; text: row.d ? row.d.alias : ""; elide: Text.ElideRight; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.Medium }
                    Text { width: parent.width; text: row.d ? v.sub(row.d) : ""; elide: Text.ElideRight; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    AirBadge { anchors.verticalCenter: parent.verticalCenter
                        tone: row.d && row.d.blocked ? "red" : (row.d && row.d.online ? "green" : "gray")
                        text: row.d && row.d.blocked ? "Bloqueado" : (row.d && row.d.online ? "Cerca" : "Sin conexión") }
                    AirTool {
                        visible: !!row.d && !row.d.blocked
                        implicitWidth: 32; implicitHeight: 32
                        tip: row.d && row.d.priority ? "Quitar prioridad" : "Priorizar"
                        onClicked: v.act(row.d, row.d.priority ? "unpriority" : "priority")
                        AirStar { anchors.centerIn: parent; filled: row.d ? row.d.priority : false; color: row.d && row.d.priority ? AirStyle.warn : AirStyle.dim }
                    }
                    AirTool {
                        id: more; symbol: "ellipsis"; iconSize: 18; implicitWidth: 32; implicitHeight: 32; tip: "Más acciones"
                        onClicked: menu.opened ? menu.close() : menu.open()
                        AirMenu {
                            id: menu; parent: more; minWidth: 200
                            x: more.width - width; y: more.height + 4
                            items: row.d ? [{ label: "Poner foto…", icon: "photo" }, { label: "Quitar foto", icon: "trash" }, { sep: true }, { label: row.d.blocked ? "Desbloquear" : "Bloquear dispositivo", icon: "xmark" }, { sep: true }, { label: "Olvidar dispositivo", icon: "trash", tone: "bad" }] : []
                            onChosen: i => { if (i === 0) v.app.choosePhoto(row.d); else if (i === 1) v.app.removePhoto(row.d); else if (i === 3) v.act(row.d, row.d.blocked ? "unblock" : "block"); else if (i === 5) v.forgetting = row.d; }
                        }
                    }
                }
            }
        }
    }

    AirEmpty {
        visible: app.st !== null && v.all.length === 0
        title: "Aún no conozco ningún dispositivo"; text: "Abre LocalSend en tu iPhone y aparecerá aquí. También puedes añadirlo por su dirección IP."
        MacIcon { anchors.horizontalCenter: parent.horizontalCenter; symbol: "iphone"; size: 40; color: AirStyle.faint }
        action: AirBtn { x: (parent.width - width) / 2; kind: "primary"; text: "Buscar dispositivos"; onClicked: v.app.rescan() }
    }

    AirDialog {
        open: v.forgetting !== null
        title: "¿Olvidar este dispositivo?"
        text: v.forgetting ? "Se quita " + v.forgetting.alias + " de la lista junto con su prioridad o bloqueo. Volverá a aparecer si te envía algo." : ""
        confirmLabel: "Olvidar"
        onCancelled: v.forgetting = null
        onConfirmed: { const d = v.forgetting; v.forgetting = null; v.act(d, "forget"); }
    }
}
