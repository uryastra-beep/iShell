import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../../"
import "../../components"

// Notification Center, opened from the date and time like macOS: the notifications grouped by app
// (a group shows as a stack; click it to spread it out), then the widgets: a clock, the batteries
// and the month calendar. No panel behind it: every card and widget is its own Liquid Glass piece,
// each refracting the part of the screen under it.
Item {
    id: nc
    width: 344 + 16
    height: Math.min(col.implicitHeight + 16, screenSize.y - 52)
    signal done()
    signal request(string name)

    // from PopupLayer, shared with every glass piece inside
    property var backdrop: null
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screenSize: Qt.vector2d(1920, 1080)

    // the apps whose stack is spread out
    property var expanded: ({})
    function toggleGroup(app) { const e = Object.assign({}, expanded); e[app] = !e[app]; expanded = e; }

    // where a glass piece sits on the screen; tick re-runs it after the layout moves
    property int tick: 0
    function originOf(item, contentY, t) {
        const p = item.mapToItem(nc, 0, 0);
        return Qt.vector2d(nc.origin.x + p.x, nc.origin.y + p.y);
    }

    component Glass: GlassPanel {
        id: gp
        autoShow: true
        backdrop: nc.backdrop
        screenSize: nc.screenSize
        origin: nc.originOf(gp, flick.contentY, nc.tick)
        radius: 20
    }
    component Card: NotificationCard {
        id: cd
        width: 344
        backdrop: nc.backdrop
        screenSize: nc.screenSize
        origin: nc.originOf(cd, flick.contentY, nc.tick)
    }
    component Pill: Rectangle {
        id: pill
        property string text: ""
        property string glyph: ""
        signal clicked()
        width: glyph !== "" ? 24 : label.implicitWidth + 20
        height: 24; radius: 12
        color: ph.containsMouse ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(1, 1, 1, 0.18)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
        Text {
            id: label
            anchors.centerIn: parent
            text: pill.glyph !== "" ? pill.glyph : pill.text
            color: Theme.fg
            font.family: pill.glyph !== "" && pill.glyph !== "\u2715" ? Theme.iconFont : Theme.fontFamily
            font.pixelSize: pill.glyph !== "" ? 12 : 12; font.weight: Font.Medium
        }
        MouseArea { id: ph; anchors.fill: parent; hoverEnabled: true; onClicked: pill.clicked() }
    }

    MouseArea { anchors.fill: parent }   // clicks between the pieces do not close it

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight + 16
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onContentYChanged: nc.tick++

        Column {
            id: col
            x: 8; y: 8
            width: 344
            spacing: 10
            onImplicitHeightChanged: Qt.callLater(() => nc.tick++)

            // ---------------------------------------------------------- notifications
            Item {
                visible: Notifs.count > 0
                width: parent.width; height: 26
                Text {
                    anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                    text: I18n.tr("Notification Center")
                    color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25)
                }
                Pill { anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                       glyph: "\u2715"; onClicked: Notifs.clearAll() }   // macOS 27: a round ✕ that clears them all
            }

            Repeater {
                model: Notifs.groups
                delegate: Column {
                    id: group
                    required property var modelData
                    readonly property bool many: modelData.items.length > 1
                    readonly property bool open: many && nc.expanded[modelData.app] === true
                    width: parent.width
                    spacing: 8

                    // spread out: the app's name, Show Less and clear
                    Item {
                        visible: group.open
                        width: parent.width; height: 26
                        Text {
                            anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                            width: parent.width - 150; elide: Text.ElideRight
                            text: group.modelData.app
                            color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold
                            style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25)
                        }
                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Pill { text: I18n.tr("Show Less"); onClicked: nc.toggleGroup(group.modelData.app) }
                            Pill { glyph: "\u{f0156}"; onClicked: Notifs.clearApp(group.modelData.app) }
                        }
                    }

                    // spread out: every notification
                    Repeater {
                        model: group.open ? group.modelData.items : []
                        delegate: Card {
                            required property var modelData
                            entry: modelData
                            onClicked: { Notifs.activate(modelData.key); }
                            onCloseClicked: Notifs.dismiss(modelData.key)
                            onAction: id => Notifs.invoke(modelData.key, id)
                        }
                    }

                    // a stack: the newest on top, two edges peeking out under it
                    Item {
                        visible: !group.open
                        width: parent.width
                        height: top.height + (group.many ? Math.min(2, group.modelData.items.length - 1) * 7 : 0)

                        Rectangle {
                            visible: group.modelData.items.length > 2
                            x: 24; y: top.height - 20 + 14; z: -2
                            width: parent.width - 48; height: 20; radius: 12
                            color: Qt.rgba(0.08, 0.08, 0.10, 0.26)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                        }
                        Rectangle {
                            visible: group.many
                            x: 12; y: top.height - 20 + 7; z: -1
                            width: parent.width - 24; height: 20; radius: 14
                            color: Qt.rgba(0.08, 0.08, 0.10, 0.36)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                        }
                        Card {
                            id: top
                            entry: group.modelData.items[0]
                            onClicked: group.many ? nc.toggleGroup(group.modelData.app) : Notifs.activate(entry.key)
                            onCloseClicked: group.many ? Notifs.clearApp(group.modelData.app) : Notifs.dismiss(entry.key)
                            onAction: id => Notifs.invoke(entry.key, id)
                        }
                        // how many are in the stack
                        Rectangle {
                            visible: group.many && !top.hovered
                            anchors { right: top.right; rightMargin: 10; bottom: top.bottom; bottomMargin: 8 }
                            width: n.implicitWidth + 12; height: 18; radius: 9
                            color: Qt.rgba(1, 1, 1, 0.18)
                            Text {
                                id: n
                                anchors.centerIn: parent
                                text: (group.modelData.items.length - 1) + " " + I18n.tr("more")
                                color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium
                            }
                        }
                    }
                }
            }

            // ---------------------------------------------------------- widgets
            Row {
                width: parent.width
                spacing: 10

                // analog clock, macOS style: dark face, white hands, orange seconds
                Glass {
                    width: 167; height: 167; pad: 0
                    SystemClock { id: clock; precision: SystemClock.Seconds }
                    Canvas {
                        id: face
                        width: 167; height: 167
                        property var t: clock.date
                        onTChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            const w = width, c = w / 2, r = w / 2 - 14;
                            ctx.reset();
                            ctx.fillStyle = "#1c1c1e";
                            ctx.beginPath(); ctx.arc(c, c, r, 0, Math.PI * 2); ctx.fill();
                            ctx.fillStyle = "#f5f5f7";
                            ctx.textAlign = "center"; ctx.textBaseline = "middle";
                            ctx.font = "600 13px '" + Theme.fontFamily + "'";
                            for (let i = 1; i <= 12; i++) {
                                const a = i / 12 * Math.PI * 2;
                                ctx.fillText(String(i), c + Math.sin(a) * (r - 14), c - Math.cos(a) * (r - 14));
                            }
                            const d = face.t;
                            const s = d.getSeconds(), m = d.getMinutes() + s / 60, h = d.getHours() % 12 + m / 60;
                            function hand(angle, len, width, color) {
                                ctx.strokeStyle = color; ctx.lineWidth = width; ctx.lineCap = "round";
                                ctx.beginPath();
                                ctx.moveTo(c - Math.sin(angle) * 8, c + Math.cos(angle) * 8);
                                ctx.lineTo(c + Math.sin(angle) * len, c - Math.cos(angle) * len);
                                ctx.stroke();
                            }
                            hand(h / 12 * Math.PI * 2, r * 0.48, 4, "#f5f5f7");
                            hand(m / 60 * Math.PI * 2, r * 0.74, 3, "#f5f5f7");
                            hand(s / 60 * Math.PI * 2, r * 0.82, 1.5, "#ff9f0a");
                            ctx.fillStyle = "#ff9f0a";
                            ctx.beginPath(); ctx.arc(c, c, 3, 0, Math.PI * 2); ctx.fill();
                        }
                    }
                }

                // batteries (laptop + Bluetooth devices that report one), or today's date without any
                Glass {
                    id: batt
                    width: 167; height: 167; pad: 14
                    readonly property var dev: UPower.displayDevice
                    readonly property var items: {
                        const out = [];
                        if (dev && dev.ready && dev.isLaptopBattery)
                            out.push({ glyph: "\u{f0322}", pct: Math.round(dev.percentage * 100), charging: dev.state === UPowerDeviceState.Charging });
                        for (const d of Sys.btConnected)
                            if (d.batteryAvailable && out.length < 4) out.push({ glyph: "\u{f00b0}", pct: Math.round(d.battery * 100), charging: false });
                        return out;
                    }

                    Grid {
                        visible: batt.items.length > 0
                        x: (batt.width - batt.pad * 2 - width) / 2
                        y: (batt.height - batt.pad * 2 - height) / 2
                        columns: 2; spacing: 14
                        Repeater {
                            model: batt.items
                            delegate: Column {
                                required property var modelData
                                spacing: 4
                                Item {
                                    width: 52; height: 52
                                    Canvas {
                                        anchors.fill: parent
                                        property real p: modelData.pct / 100
                                        onPChanged: requestPaint()
                                        onPaint: {
                                            const ctx = getContext("2d"), c = width / 2, r = c - 4;
                                            ctx.reset(); ctx.lineWidth = 5; ctx.lineCap = "round";
                                            ctx.strokeStyle = "rgba(255,255,255,0.18)";
                                            ctx.beginPath(); ctx.arc(c, c, r, 0, Math.PI * 2); ctx.stroke();
                                            ctx.strokeStyle = modelData.pct <= 20 && !modelData.charging ? "#ff453a" : "#30d158";
                                            ctx.beginPath(); ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + p * Math.PI * 2); ctx.stroke();
                                        }
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.charging ? "\u{f140b}" : modelData.glyph
                                        color: Theme.fg; font.family: Theme.iconFont; font.pixelSize: 18
                                    }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.pct + "%"
                                    color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                                }
                            }
                        }
                    }

                    Column {   // no batteries: the day, like the small Calendar widget
                        visible: batt.items.length === 0
                        x: 4; y: 2
                        spacing: 0
                        Text {
                            text: Qt.locale(I18n.es ? "es_ES" : "en_US").toString(clock.date, "dddd").toUpperCase()
                            color: Theme.red; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold
                        }
                        Text {
                            text: clock.date.getDate()
                            color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 52; font.weight: Font.Light
                        }
                        Text {
                            text: I18n.tr("No events today")
                            color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 12
                        }
                    }
                }
            }

            // month calendar
            CalendarMenu {
                id: cal
                width: 344
                radius: 20
                backdrop: nc.backdrop
                screenSize: nc.screenSize
                origin: nc.originOf(cal, flick.contentY, nc.tick)
            }
        }
    }
}
