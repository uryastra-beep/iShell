import QtQuick
import Quickshell
import Quickshell.Io
import "../mac"
import "../../"

// Settings: this computer, reception, files, iPhone shortcut. Grouped rows like macOS.
Item {
    id: v
    property var app
    property var sc: null
    readonly property var froms: [{ value: "everyone", label: "Todos" }, { value: "favorites", label: "Solo favoritos" }, { value: "custom", label: "Personalizado" }, { value: "none", label: "Ninguno" }]
    readonly property var fromNote: ({ everyone: "Cualquier dispositivo de tu red puede enviarte, salvo los bloqueados.", favorites: "Solo los dispositivos con estrella en Dispositivos.", custom: "Elige abajo quién puede enviarte.", none: "No se acepta nada de nadie." })
    readonly property var keeps: [{ value: "7", label: "7 días" }, { value: "15", label: "15 días" }, { value: "30", label: "30 días" }, { value: "90", label: "90 días" }, { value: "0", label: "Nunca" }]
    readonly property var st: app.st
    readonly property var people: st ? st.devices.filter(d => !d.blocked) : []
    property bool nameInit: false
    function commitName() {
        const n = nameField.text.trim();
        if (!n) { nameField.text = st ? st.self.alias : ""; return; }
        if (st && n !== st.self.alias) app.saveSettings({ alias: n }, "Nombre actualizado");
    }
    onStChanged: if (st && !nameInit) { nameField.text = st.self.alias; nameInit = true; }
    Component.onCompleted: { app.call("GET", "/api/shortcut", null, r => v.sc = r); if (st) { nameField.text = st.self.alias; nameInit = true; } }
    Process { id: clip }
    function copyLink() { if (!sc) return; clip.command = ["wl-copy", "--", sc.url]; clip.running = true; app.toast("Enlace copiado", "Pégalo en el Atajo de tu iPhone", "ok"); }
    function renew() { app.call("POST", "/api/shortcut/rotate", {}, r => { v.sc = r; app.toast("Enlace renovado", "El Atajo anterior dejó de funcionar", "ok"); }, e => app.toast("No se pudo renovar", e, "bad")); }

    Rectangle { anchors.fill: parent; color: AirStyle.bg }
    Flickable {
        id: fl
        anchors.fill: parent; clip: true; contentWidth: width; contentHeight: col.height + 40; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 24; y: 8; width: Math.min(720, fl.width - 48); spacing: 0
            component Grp: Text { topPadding: 16; bottomPadding: 8; leftPadding: 8; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs; font.weight: Font.DemiBold }
            component Lab: Column {
                property string k: ""; property string d: ""; property bool mono: false
                spacing: 2
                Text { width: parent.width; text: parent.k; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.Medium; wrapMode: Text.Wrap }
                Text { visible: parent.d !== ""; width: parent.width; text: parent.d; color: AirStyle.dim; font.family: parent.mono ? "monospace" : AirStyle.font; font.pixelSize: AirStyle.tSm; wrapMode: parent.mono ? Text.NoWrap : Text.Wrap; elide: parent.mono ? Text.ElideMiddle : Text.ElideNone }
            }

            Grp { text: "Este equipo" }
            Rectangle {
                width: parent.width; height: 56; radius: 10; color: AirStyle.surface; border.width: 1; border.color: AirStyle.line
                AirAvatar { x: 16; anchors.verticalCenter: parent.verticalCenter; size: 36; device: ({ alias: nameField.text, type: "mobile" }); photoUrl: Settings.accountPhoto !== "" ? "file://" + Settings.accountPhoto : "" }
                Lab { x: 62; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 306; k: "Nombre"; d: "Así te ven los demás dispositivos." }
                AirField { id: nameField; search: false; alignRight: true; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } onAccepted: { v.commitName(); } onFocusedChanged: if (!focused) v.commitName() }
            }

            Grp { text: "Recepción" }
            Rectangle {
                width: parent.width; height: recv.height; radius: 10; color: AirStyle.surface; border.width: 1; border.color: AirStyle.line
                Column {
                    id: recv; width: parent.width
                    Item {   // Recibir de
                        width: parent.width; height: rc.height + 24
                        Column { id: rc; x: 16; y: 12; width: parent.width - 32; spacing: 12
                            Lab { width: parent.width; k: "Recibir de"; d: v.st ? v.fromNote[v.st.receive_from] : "" }
                            AirSeg { width: parent.width; options: v.froms; value: v.st ? v.st.receive_from : ""; tip: "Quién puede enviarte archivos"
                                onPicked: x => v.app.saveSettings({ receive_from: x }, x === "none" ? "Recepción desactivada" : "Recepción actualizada") }
                            Column {
                                visible: v.st && v.st.receive_from === "custom"; width: parent.width; spacing: 4
                                Repeater {
                                    model: v.people
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: parent.width; height: 48; radius: 8; color: AirStyle.hover
                                        AirAvatar { x: 12; anchors.verticalCenter: parent.verticalCenter; size: 32; device: modelData }
                                        Text { x: 56; width: parent.width - 56 - 70; anchors.verticalCenter: parent.verticalCenter; text: modelData.alias; elide: Text.ElideRight; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd; font.weight: Font.Medium }
                                        AirSwitch { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } tip: "Permitir a " + modelData.alias
                                            checked: v.st && v.st.allowed.indexOf(modelData.fp) >= 0
                                            onToggled: on => v.app.deviceAction(modelData.fp, on ? "allow" : "disallow", null) }
                                    }
                                }
                                Text { visible: v.people.length === 0; width: parent.width; wrapMode: Text.Wrap; text: "Todavía no conozco ningún dispositivo. Abre LocalSend en tu iPhone y aparecerá aquí."; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm }
                            }
                        }
                    }
                    Rectangle { width: parent.width; height: 1; color: AirStyle.line }
                    Item {
                        width: parent.width; height: Math.max(56, l2.height + 24)
                        Lab { id: l2; x: 16; y: 12; width: parent.width - 100; k: "Aceptar manualmente"; d: "Cuando alguien te envíe algo, aparecen Aceptar y Rechazar en la Dynamic Island. Si no respondes en 30 s se rechaza." }
                        AirSwitch { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } tip: "Aceptar manualmente"; checked: v.st ? v.st.manual_accept : false
                            onToggled: on => v.app.saveSettings({ manual_accept: on }, on ? "Aceptación manual activada" : "Aceptación manual desactivada") }
                    }
                    Rectangle { width: parent.width; height: 1; color: AirStyle.line }
                    Item {
                        width: parent.width; height: Math.max(56, l3.height + 24)
                        Lab { id: l3; x: 16; y: 12; width: parent.width - 100; k: "Mostrar “Recibiendo…”"; d: "Muestra en la Dynamic Island una barra de progreso mientras llega un archivo." }
                        AirSwitch { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } tip: "Mostrar Recibiendo"; checked: v.st ? v.st.show_progress !== false : false
                            onToggled: on => v.app.saveSettings({ show_progress: on }, on ? "Progreso en la isla activado" : "Progreso en la isla desactivado") }
                    }
                }
            }

            Grp { text: "Archivos" }
            Rectangle {
                width: parent.width; height: files.height; radius: 10; color: AirStyle.surface; border.width: 1; border.color: AirStyle.line
                Column {
                    id: files; width: parent.width
                    Item {
                        width: parent.width; height: 56
                        Lab { x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 130; k: "Carpeta"; d: v.st ? v.st.self.dest : ""; mono: true }
                        AirBtn { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: "Mostrar"
                            onClicked: if (v.st) v.app.fileAction("reveal", [v.st.self.dest + "/x"], undefined, null) }
                    }
                    Rectangle { width: parent.width; height: 1; color: AirStyle.line }
                    Item {
                        width: parent.width; height: kc.height + 24
                        Column { id: kc; x: 16; y: 12; width: parent.width - 32; spacing: 12
                            Lab { width: parent.width; k: "Borrar después de"; d: "Los archivos que sigan en la carpeta pasan a la Papelera. Los que muevas a otro sitio no se tocan." }
                            AirSeg { width: parent.width; options: v.keeps; value: v.st ? String(v.st.retention_days) : ""; tip: "Borrar archivos después de"
                                onPicked: x => v.app.saveSettings({ retention_days: Number(x) }, x === "0" ? "No se borrará nada solo" : "Se borran a los " + x + " días") }
                        }
                    }
                }
            }

            Grp { text: "Atajo de iPhone" }
            Rectangle {
                width: parent.width; height: sca.height; radius: 10; color: AirStyle.surface; border.width: 1; border.color: AirStyle.line
                Column {
                    id: sca; width: parent.width
                    Item {
                        width: parent.width; height: s1.height + 24
                        Column { id: s1; x: 16; y: 12; width: parent.width - 32; spacing: 12
                            Lab { width: parent.width; k: "Enlace de envío"; d: "Con este enlace tu iPhone manda archivos desde la hoja de compartir, sin abrir LocalSend ni aceptar nada. Solo funciona en tu red local." }
                            Rectangle { width: parent.width; height: lk.height + 24; radius: 10; color: AirStyle.hover
                                Text { id: lk; x: 12; y: 12; width: parent.width - 24; text: v.sc ? v.sc.url : "…"; wrapMode: Text.WrapAnywhere; color: AirStyle.text; font.family: "monospace"; font.pixelSize: AirStyle.tSm } }
                            Row { spacing: 8; AirBtn { text: "Copiar enlace"; onClicked: v.copyLink() } AirBtn { text: "Renovar"; onClicked: v.renew() } }
                        }
                    }
                    Rectangle { width: parent.width; height: 1; color: AirStyle.line }
                    Item {
                        width: parent.width; height: s2.height + 24
                        Column { id: s2; x: 16; y: 12; width: parent.width - 32; spacing: 12
                            Lab { width: parent.width; k: "Crear el Atajo (una vez)"; d: "" }
                            Column { width: parent.width; spacing: 8
                                Repeater {
                                    model: [
                                        "Atajos → nuevo atajo → ajustes: activa <b>Mostrar en la hoja de compartir</b> y acepta <b>Imágenes, Medios y Archivos</b>.",
                                        "Añade <b>Repetir con cada elemento</b> sobre <i>Entrada del atajo</i>.",
                                        "Dentro, añade <b>Obtener contenido de URL</b> con el enlace de arriba. Método <b>POST</b>, cuerpo <b>Archivo</b> = <i>Elemento repetido</i>.",
                                        "Añade un encabezado <b>X-Filename</b> con el <i>Nombre</i> del elemento repetido.",
                                        "Ponle de nombre «Enviar a PC». Compartir → Enviar a PC."
                                    ]
                                    delegate: Row { spacing: 8; width: parent.width
                                        Text { width: 16; text: (index + 1) + "."; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm; horizontalAlignment: Text.AlignRight }
                                        Text { width: parent.width - 24; text: modelData; textFormat: Text.StyledText; wrapMode: Text.Wrap; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm } }
                                }
                            }
                        }
                    }
                }
            }
            Text { topPadding: 16; leftPadding: 8; width: parent.width - 16; wrapMode: Text.Wrap; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm
                text: v.st ? "Airdrop funciona con LocalSend: cualquier dispositivo con la app puede enviarte y recibir de ti. Puerto " + v.st.self.port + "." : "" }
        }
    }
}
