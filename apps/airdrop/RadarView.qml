import QtQuick
import "../mac"
import "Fmt.js" as Fmt

// Replica of the Finder > AirDrop radar (ref/medidas.md): rings every 82 px, the blue glyph 109 px above the bottom edge,
// people on the 3rd ring (r = 247) spread every ~37.5 degrees, 63 px avatars, the discoverability link under the text.
Item {
    id: r
    property var app
    property bool dragging: false
    property string dropOn: ""
    clip: true
    readonly property real step: 82
    readonly property real av: 63
    readonly property real spread: 37.4
    readonly property real cx: width / 2
    readonly property real cy: height - 109
    readonly property int rmax: Math.ceil(Math.hypot(width / 2, cy) / step) + 1
    readonly property var nearby: app ? app.nearby : []
    readonly property var froms: [{ value: "none", label: "Nadie" }, { value: "favorites", label: "Solo favoritos" }, { value: "everyone", label: "Todos" }, { value: "custom", label: "Personalizado" }]
    readonly property string fromLabel: { const f = froms.find(o => o.value === (app && app.st ? app.st.receive_from : "")); return f ? f.label : "…"; }

    // first 5 on ring 3, the rest on ring 4, then ring 2 (clamped so nobody leaves the window)
    readonly property var placed: {
        const room = Math.max(60, cy - av / 2 - 24), rings = [3, 4, 2, 5], out = [], n = nearby.length;
        for (let i = 0; i < n; i++) {
            const ri = Math.floor(i / 5), inRing = Math.min(5, n - ri * 5), k = i % 5;
            const rad = Math.min(step * rings[Math.min(ri, rings.length - 1)], room);
            const st = inRing === 1 ? 0 : Math.min(spread, 150 / (inRing - 1));
            const a = (k - (inRing - 1) / 2) * st * Math.PI / 180;
            out.push({ d: nearby[i], x: cx + Math.sin(a) * rad, y: cy - Math.cos(a) * rad });
        }
        return out;
    }
    readonly property string line: dragging ? (dropOn ? "Suelta para enviar" : "Suelta para preparar el envío")
        : app && app.picked.length ? (app.picked.length === 1 ? app.picked[0].name : app.picked.length + " archivos listos · elige a quién enviarlos")
        : "AirDrop te permite compartir al instante con personas cercanas."

    function toPaths(urls) { return urls.map(u => decodeURIComponent(u.toString().replace(/^file:\/\//, ""))); }
    function fly(fp) {
        const n = nodes.itemAt(placed.findIndex(p => p.d.fp === fp));
        if (!n) return;
        flyer.x = cx - 14; flyer.y = cy - 17; flyer.opacity = 1; flyer.scale = 1;
        flyX.to = n.x + 75 - 14; flyY.to = n.y + 31.5 - 17;
        flyAnim.restart();
    }
    Connections { target: r.app; function onFlyRequested(fp) { r.fly(fp); } }

    Rectangle { anchors.fill: parent; color: AirStyle.bg }

    DropArea {
        anchors.fill: parent
        onEntered: r.dragging = true
        onExited: { r.dragging = false; r.dropOn = ""; }
        onDropped: drop => { r.dragging = false; r.dropOn = ""; r.app.addPicked(r.toPaths(drop.urls)); }
    }

    Repeater {
        model: r.rmax
        delegate: Rectangle {
            required property int index
            readonly property real rad: r.step * (index + 1)
            x: r.cx - rad; y: r.cy - rad; width: rad * 2; height: rad * 2; radius: rad
            color: "transparent"; antialiasing: true
            border.width: 1
            border.color: r.dragging ? Qt.rgba(90 / 255, 154 / 255, 248 / 255, 0.45) : AirStyle.line
        }
    }

    Repeater {
        id: nodes
        model: r.placed
        delegate: Item {
            id: node
            required property var modelData
            readonly property var d: modelData.d
            readonly property var t: r.app.latest(d.fp)
            readonly property bool busy: t !== undefined && ["waiting", "sending", "queued"].indexOf(t.state) >= 0
            readonly property bool hot: r.dropOn === d.fp
            readonly property string status: r.app.sendLabel(t)
            x: modelData.x - 75; y: modelData.y - 31.5; width: 150; height: 31.5 + 63 + 40
            Accessible.name: busy ? "Cancelar envío a " + d.alias : "Enviar a " + d.alias
            Accessible.role: Accessible.Button
            Item {
                id: avBox
                x: 43.5; y: 0; width: 63; height: 63
                scale: ma.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                AirAvatar { anchors.fill: parent; device: node.d; size: 63
                    progress: node.t && node.t.state === "sending" ? r.app.pct(node.t) : (node.t && node.t.state === "done" ? 1 : -1) }
                Rectangle { visible: node.hot; anchors.fill: parent; anchors.margins: -3; radius: width / 2; color: "transparent"; border.width: 3; border.color: AirStyle.accent }
                Rectangle { anchors.fill: parent; radius: width / 2; color: "white"; opacity: ma.containsMouse ? 0.08 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
            }
            Text {
                y: 66; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: node.d.alias; color: node.busy ? AirStyle.accent : "#e0e0e0"
                font.family: AirStyle.font; font.pixelSize: AirStyle.tMd
            }
            Text {
                visible: node.status !== ""; y: 83; width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: node.status; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs
                color: node.t && node.t.state === "done" ? AirStyle.ok : (node.t && ["declined", "error", "busy"].indexOf(node.t.state) >= 0 ? AirStyle.bad : AirStyle.faint)
            }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: r.app.sendTo(node.d, null) }
            DropArea {
                anchors.fill: parent
                onEntered: { r.dragging = true; r.dropOn = node.d.fp; }
                onExited: { if (r.dropOn === node.d.fp) r.dropOn = ""; }
                onDropped: drop => { r.dragging = false; r.dropOn = ""; r.app.sendTo(node.d, r.toPaths(drop.urls)); }
            }
        }
    }

    Item {   // nobody around
        visible: !!r.app && r.app.st !== null && r.nearby.length === 0
        x: r.cx - 170; y: Math.max(60, r.cy - 150); width: 340; height: 48
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "No se encontró a nadie"; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.DemiBold }
        Text { y: 24; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Abre LocalSend en tu iPhone y déjalo en pantalla, en la misma red."; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd }
    }

    Item {   // the blue glyph: click to choose files
        id: core
        x: r.cx - 38; y: r.cy - 38; width: 76; height: 76
        scale: cma.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        AirMark { anchors.centerIn: parent; size: 60; color: AirStyle.accent; opacity: cma.containsMouse ? 0.88 : 1 }
        Accessible.name: "Elegir archivos para enviar"; Accessible.role: Accessible.Button
        MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: r.app.pick() }
    }
    Text {
        x: r.cx - width / 2; y: r.cy + 52 - height / 2
        width: Math.max(260, r.width * 0.6); horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
        text: r.line; color: "#e0e0e0"; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd
    }
    Item {
        id: link
        x: r.cx - width / 2; y: r.cy + 78 - height / 2; width: lrow.width + 8; height: 20
        Row {
            id: lrow; anchors.centerIn: parent; spacing: 2
            Text { text: "Permitir que me descubran: " + r.fromLabel; color: AirStyle.accent; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd; opacity: lma.containsMouse ? 0.88 : 1 }
            MacIcon { anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.down"; size: 11; color: AirStyle.accent }
        }
        Accessible.name: "Permitir que me descubran"; Accessible.role: Accessible.Button
        MouseArea { id: lma; anchors.fill: parent; hoverEnabled: true; onClicked: menu.opened ? menu.close() : menu.open() }
        AirMenu {
            id: menu
            parent: link; minWidth: 180
            x: (link.width - width) / 2; y: -height - 6
            items: r.froms.map(o => ({ label: o.label, check: r.app && r.app.st ? r.app.st.receive_from === o.value : false }))
            onChosen: i => r.app.saveSettings({ receive_from: r.froms[i].value }, "")
        }
    }

    Rectangle {   // a document flies from the glyph to the chosen device
        id: flyer
        width: 28; height: 34; radius: 5; color: "#e8e8ea"; opacity: 0
    }
    ParallelAnimation {
        id: flyAnim
        NumberAnimation { id: flyX; target: flyer; property: "x"; duration: 460; easing.type: Easing.OutCubic }
        NumberAnimation { id: flyY; target: flyer; property: "y"; duration: 460; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "scale"; to: 0.3; duration: 460; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "opacity"; to: 0; duration: 460; easing.type: Easing.OutCubic }
    }
}
