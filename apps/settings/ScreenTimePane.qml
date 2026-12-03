import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// Screen Time, replica of the iPhone Settings > Screen Time (refs in ref/screentime/): Day / Week switch, week
// chart stacked by category, Most Used, Pickups and Notifications.
// Data: the island's tracker (desktop/quickshell/ishell-island/ScreenTimeStore.qml) writes
// ~/.local/state/ishell-island-screen-time.json per day: seconds while the PC is not idle, seconds per hour, seconds per
// focused app, pickups (coming back from 60 s idle; credited to the first app used), notifications per app.
// Approximate: each 10 s sample goes to the app focused at that moment. Days recorded before the per-app update only
// have totals, so their bars are gray ("Other") and they add nothing to the lists.
ColumnLayout {
    id: pane
    spacing: 16

    // ---- iPhone tokens, measured from ref/screentime/*.webp (dark) with the iOS light counterparts
    readonly property bool dark: Pal.dark
    readonly property color cardColor: dark ? "#1c1c1e" : "#ffffff"
    readonly property color blue: dark ? "#0091ff" : "#007aff"
    readonly property color cyan: "#00cfe3"
    readonly property color red: "#ff4245"
    readonly property color dim: dark ? "#969698" : "#8a8a8e"
    readonly property color faint: dark ? "#616063" : "#aeaeb2"
    readonly property color text: dark ? "#ffffff" : "#000000"
    readonly property color track: dark ? "#636366" : "#c7c7cc"
    readonly property color line: dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)
    readonly property int cardRadius: 26
    readonly property int pad: 20

    // ---- state
    property var days: ({})
    property bool loaded: false
    property date lastLoad: new Date()
    property string mode: "week"                 // "week" | "day"
    property int offset: 0                       // weeks / days back from now (0 = this week / today)
    property int selected: -1                    // week mode: a tapped bar
    property bool moreApps: false
    property bool morePick: false
    property bool moreNotif: false
    onModeChanged: { offset = 0; selected = -1; }
    onOffsetChanged: selected = -1

    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/ishell-island-screen-time.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { const j = JSON.parse(text()); pane.days = (j && j.days) ? j.days : ({}); } catch (e) { pane.days = ({}); }
            pane.loaded = true; pane.lastLoad = new Date();
        }
        onLoadFailed: pane.loaded = true
    }
    Timer { interval: 30000; repeat: true; running: true; onTriggered: store.reload() }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    // ---- date helpers (local time, week starts on Monday like the reference)
    function key(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
    function entryOf(d) {
        const e = days[key(d)] || ({});
        return { date: d, secs: e.seconds || 0, hours: e.hours || [], apps: e.apps || ({}), pickups: e.pickups || 0,
                 pickupApps: e.pickupApps || ({}), notifs: e.notifs || 0, notifApps: e.notifApps || ({}), has: !!days[key(d)] };
    }
    readonly property date todayDate: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
    readonly property date monday: addDays(todayDate, -((todayDate.getDay() + 6) % 7) + offset * 7)
    // the shown range: 7 days Mon..Sun, or one day
    readonly property var range: {
        const out = [];
        if (mode === "day") out.push(entryOf(addDays(todayDate, offset)));
        else for (let i = 0; i < 7; i++) out.push(entryOf(addDays(monday, i)));
        return out;
    }
    readonly property var chosen: selected >= 0 && mode === "week" ? [range[selected]] : range
    readonly property bool canGoBack: Object.keys(days).some(k => k < key(range[0].date))   // anything recorded before this range?
    readonly property bool canGoFwd: offset < 0

    function sumOf(list, f) { return list.reduce((s, d) => s + f(d), 0); }
    // average per day over the days of the range that already happened and were recorded
    function avgOf(f) {
        if (mode === "day") return f(range[0]);
        const have = range.filter(d => d.date <= todayDate && d.has);
        return have.length ? sumOf(have, f) / have.length : 0;
    }
    readonly property real totalSecs: sumOf(chosen, d => d.secs)
    readonly property real avgSecs: avgOf(d => d.secs)
    readonly property real shownSecs: selected >= 0 || mode === "day" ? totalSecs : avgSecs
    readonly property real prevAvg: {   // average of the week before, when it was recorded
        if (mode !== "week") return 0;
        const prev = [];
        for (let i = 0; i < 7; i++) prev.push(entryOf(addDays(monday, i - 7)));
        const have = prev.filter(d => d.has && d.secs > 0);
        return have.length ? sumOf(have, d => d.secs) / have.length : 0;
    }
    readonly property real changePct: prevAvg > 0 && selected < 0 && avgSecs > 0 ? Math.round((avgSecs - prevAvg) / prevAvg * 100) : NaN

    // ---- categories (from the apps' desktop entries); colours follow the iPhone's legend
    readonly property var cats: [
        { id: "social", name: I18n.tr("Social"), color: "#0a84ff" },
        { id: "games", name: I18n.tr("Games"), color: "#00cfe3" },
        { id: "entertainment", name: I18n.tr("Entertainment"), color: "#bf5af2" },
        { id: "productivity", name: I18n.tr("Productivity"), color: "#30d158" },
        { id: "creativity", name: I18n.tr("Creativity"), color: "#ff6482" },
        { id: "reading", name: I18n.tr("Information & Reading"), color: "#ffd60a" },
        { id: "utilities", name: I18n.tr("Utilities"), color: "#ff9f0a" } ]
    readonly property color otherColor: dark ? "#3a3a3c" : "#d1d1d6"
    // reading the model's size makes every binding that looks an app up re-run once the desktop entries have loaded
    function entryFor(id) { const n = DesktopEntries.applications.values.length; return n >= 0 ? DesktopEntries.heuristicLookup(id) : null; }
    function catOf(id) {
        const e = entryFor(id), c = e && e.categories ? Array.from(e.categories) : [];
        const has = x => c.indexOf(x) >= 0;
        if (has("Game")) return "games";
        if (has("Chat") || has("InstantMessaging") || has("Email") || has("Telephony") || has("VideoConference")) return "social";
        if (has("WebBrowser")) return "reading";
        if (has("Audio") || has("Video") || has("AudioVideo") || has("Player") || has("Music")) return "entertainment";
        if (has("Graphics") || has("Photography") || has("2DGraphics") || has("3DGraphics")) return "creativity";
        if (has("Development") || has("Office") || has("TextEditor") || has("IDE") || has("Science") || has("Education")) return "productivity";
        if (has("Utility") || has("System") || has("Settings") || has("FileManager") || has("TerminalEmulator")) return "utilities";
        return "";
    }
    function catSecs(d) {   // seconds per category for one day; "" = other / not recorded per app
        const out = ({});
        let known = 0;
        for (const id in d.apps) { const c = catOf(id); if (c) { out[c] = (out[c] || 0) + d.apps[id]; known += d.apps[id]; } }
        out[""] = Math.max(0, d.secs - known);
        return out;
    }
    readonly property var legend: {   // the three biggest categories of what is shown
        const sum = ({});
        for (const d of chosen) { const c = catSecs(d); for (const k in c) if (k !== "") sum[k] = (sum[k] || 0) + c[k]; }
        return cats.filter(c => sum[c.id] > 0).map(c => ({ name: c.name, color: c.color, secs: sum[c.id] })).sort((a, b) => b.secs - a.secs).slice(0, 3);
    }

    // ---- lists
    function ranked(f) {   // [{id, n}] biggest first, over the chosen days
        const sum = ({});
        for (const d of chosen) { const a = f(d); for (const k in a) sum[k] = (sum[k] || 0) + a[k]; }
        return Object.keys(sum).map(k => ({ id: k, n: sum[k] })).filter(x => x.n > 0).sort((a, b) => b.n - a.n).slice(0, 10);
    }
    readonly property var topApps: ranked(d => d.apps).filter(x => x.n >= 30)   // ignore blips under 30 s
    readonly property var topPick: ranked(d => d.pickupApps)
    readonly property var topNotif: ranked(d => d.notifApps)

    // ---- formatting
    function dur(s) {
        s = Math.round(s);
        if (s < 60) return s + " s";
        const m = Math.round(s / 60);
        if (m < 60) return m + " min";
        return Math.floor(m / 60) + " h" + (m % 60 ? " " + (m % 60) + " min" : "");
    }
    function loc() { return Qt.locale(I18n.es ? "es_ES" : "en_US"); }
    function dayName(d) { const n = loc().dayName(d.getDay(), Locale.LongFormat); return n.charAt(0).toUpperCase() + n.slice(1); }
    function dayLetter(d) { return dayName(d).charAt(0); }
    function appName(id) {
        const e = entryFor(id);
        if (e && e.name) return e.name;
        const parts = String(id).split(".");
        let last = parts.pop();
        if (parts.length && ["desktop", "app", "client", "bin"].indexOf(last.toLowerCase()) >= 0) last = parts.pop();   // org.telegram.desktop -> telegram
        const n = last.replace(/[-_]+/g, " ").trim();
        return n ? n.charAt(0).toUpperCase() + n.slice(1) : String(id);
    }
    function appIcon(id) { const e = entryFor(id); return e && e.icon ? Quickshell.iconPath(e.icon, true) : ""; }
    readonly property string navLabel: {
        if (mode === "day") return offset === 0 ? I18n.tr("Today") : offset === -1 ? I18n.tr("Yesterday") : loc().toString(addDays(todayDate, offset), "d MMM");
        return offset === 0 ? I18n.tr("This week") : offset === -1 ? I18n.tr("Last week") : loc().toString(monday, "d MMM") + " – " + loc().toString(addDays(monday, 6), "d MMM");
    }
    // top of a chart axis: the first step that fits the biggest bar
    function niceMax(v, steps) { for (const s of steps) if (v <= s) return s; return steps[steps.length - 1]; }
    readonly property var hourSteps: [3600, 7200, 10800, 14400, 21600, 28800, 36000, 43200, 57600, 72000, 86400]
    readonly property real weekMax: niceMax(Math.max(avgSecs, ...range.map(d => d.secs)), hourSteps)
    function axisSecs(v) { return v >= 3600 ? (Math.round(v / 360) / 10) + " h" : v >= 60 ? Math.round(v / 60) + " min" : "0 s"; }

    // ============================================================ the bar chart (week or day)
    component Chart: Item {
        id: ch
        property var bars: []            // [{ segs: [{ v, c }], label }]
        property real maxV: 1
        property real avg: -1             // draws the "avg." line when >= 0
        property var fmt: v => String(v)
        property int sel: -1
        property int labelStep: 1
        property bool tappable: true
        signal picked(int i)
        implicitHeight: 176
        readonly property real axisW: 58
        readonly property real plotW: width - axisW
        readonly property real plotH: 120
        readonly property real slotW: plotW / Math.max(1, bars.length)
        readonly property real barW: slotW * (bars.length > 8 ? 0.55 : 0.6)
        function yFor(v) { return plotH - Math.min(1, v / maxV) * plotH; }
        readonly property bool showAvg: avg >= 0

        Rectangle { visible: ch.showAvg; width: ch.plotW + 6; height: 1; y: ch.yFor(ch.avg); color: pane.line }
        Text { visible: ch.showAvg; x: ch.plotW + 10; y: ch.yFor(ch.avg) - height / 2; text: I18n.tr("avg."); color: pane.faint; font.family: Pal.font; font.pixelSize: 16 }
        Text { x: ch.plotW + 10; y: 6 - height / 2; text: ch.fmt(ch.maxV); color: pane.faint; font.family: Pal.font; font.pixelSize: 16 }
        Text {
            visible: !ch.showAvg || Math.abs(ch.yFor(ch.maxV / 2) - ch.yFor(ch.avg)) > 20
            x: ch.plotW + 10; y: ch.yFor(ch.maxV / 2) - height / 2; text: ch.fmt(ch.maxV / 2); color: pane.faint; font.family: Pal.font; font.pixelSize: 16
        }
        Text { x: ch.plotW + 10; y: ch.plotH - height / 2; text: ch.fmt(0); color: pane.faint; font.family: Pal.font; font.pixelSize: 16 }

        Repeater {
            model: ch.bars.length
            delegate: Item {
                id: slot
                required property int index
                readonly property var b: ch.bars[index]
                readonly property bool on: ch.sel === index
                x: index * ch.slotW; width: ch.slotW; height: ch.height
                Item {   // the bar: segments stacked from the bottom (first segment at the bottom), corners rounded by the clip
                    id: stack
                    x: (parent.width - ch.barW) / 2; width: ch.barW
                    readonly property real total: slot.b.segs.reduce((s, g) => s + g.v, 0)
                    readonly property real h: total > 0 ? Math.max(6, ch.plotH - ch.yFor(total)) : 0
                    y: ch.plotH - h; height: h
                    opacity: ch.sel < 0 || slot.on ? 1 : 0.35
                    Behavior on height { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
                    Repeater {
                        model: slot.b.segs.length
                        delegate: Rectangle {
                            required property int index
                            readonly property var g: slot.b.segs[index]
                            readonly property real before: slot.b.segs.slice(0, index).reduce((s, x) => s + x.v, 0)
                            readonly property real k: stack.total > 0 ? stack.h / stack.total : 0
                            readonly property real baseH: k * g.v
                            readonly property real r: Math.min(ch.barW * 0.14, stack.h / 2)
                            // each segment reaches up under the next one, so only the bar's own ends stay rounded
                            readonly property real ext: index < slot.b.segs.length - 1 ? r : 0
                            width: stack.width; color: g.c; z: index
                            radius: Math.min(r, (baseH + ext) / 2)
                            height: baseH + ext
                            y: stack.height - before * k - baseH - ext
                        }
                    }
                }
                Text {
                    visible: index % ch.labelStep === 0
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: ch.plotH + 12 }
                    text: slot.b.label; color: slot.on ? pane.text : pane.faint; font.family: Pal.font; font.pixelSize: 16
                }
                MouseArea { anchors.fill: parent; enabled: ch.tappable; cursorShape: ch.tappable ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: ch.picked(slot.index) }
            }
        }
    }

    // ============================================================ a ranked row: icon, name, bar + value
    component AppRow: Item {
        id: ar
        property string appId: ""
        property real value: 0
        property real maxValue: 1
        property string valueText: ""
        property color barColor: pane.track
        property bool dot: false         // notifications: a red dot closes the bar
        property bool last: false
        readonly property string icon: pane.appIcon(appId)
        width: parent ? parent.width : 0; height: 56
        Rectangle {
            id: tile
            x: pane.pad - 1; anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 30; radius: 7; color: pane.dark ? "#3a3a3c" : "#e5e5ea"
            Image { anchors.fill: parent; anchors.margins: 1; visible: ar.icon !== ""; source: ar.icon; sourceSize: Qt.size(60, 60); fillMode: Image.PreserveAspectFit; mipmap: true }
            Text { visible: ar.icon === ""; anchors.centerIn: parent; text: pane.appName(ar.appId).charAt(0).toUpperCase(); color: pane.dim; font.family: Pal.font; font.pixelSize: 14; font.weight: Font.DemiBold }
        }
        Column {
            x: pane.pad + 42; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - pane.pad; spacing: 3
            Text { width: parent.width; elide: Text.ElideRight; text: pane.appName(ar.appId); color: pane.text; font.family: Pal.font; font.pixelSize: 17 }
            Row {
                spacing: 6
                readonly property real full: parent.width * 0.55
                Rectangle {
                    width: Math.max(ar.dot ? 10 : 8, parent.full * ar.value / Math.max(1, ar.maxValue)); height: ar.dot ? 10 : 6; radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter; color: ar.dot ? pane.red : ar.barColor
                    Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: ar.valueText; color: pane.dim; font.family: Pal.font; font.pixelSize: 15 }
            }
        }
        Rectangle { visible: !ar.last; x: pane.pad + 42; width: parent.width - x - pane.pad; height: 1; anchors.bottom: parent.bottom; color: pane.line }
    }

    // ============================================================ segmented Day / Week
    Rectangle {
        Layout.fillWidth: true; Layout.preferredHeight: 34
        radius: 17; color: pane.cardColor
        border.width: pane.dark ? 0 : 1; border.color: Pal.separator
        Rectangle {
            width: (parent.width - 6) / 2; height: parent.height - 6; y: 3; radius: 14
            x: 3 + (pane.mode === "week" ? width : 0)
            color: pane.dark ? "#636366" : "#e5e5ea"
            Behavior on x { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
        }
        Row {
            anchors.fill: parent
            Repeater {
                model: [{ id: "day", t: I18n.tr("Day") }, { id: "week", t: I18n.tr("Week") }]
                delegate: Item {
                    required property var modelData
                    width: parent.width / 2; height: parent.height
                    Text { anchors.centerIn: parent; text: modelData.t; color: pane.text; font.family: Pal.font; font.pixelSize: 16; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pane.mode = modelData.id }
                }
            }
        }
    }

    // ============================================================ period navigation
    Item {
        Layout.fillWidth: true; Layout.preferredHeight: 34
        Rectangle {   // back: blue when there is an earlier recorded day
            x: 6; width: 30; height: 30; radius: 15; anchors.verticalCenter: parent.verticalCenter
            color: pane.canGoBack ? pane.blue : (pane.dark ? "#3a3a3c" : "#e5e5ea")
            Text { anchors.centerIn: parent; text: "‹"; color: pane.canGoBack ? "#ffffff" : pane.faint; font.pixelSize: 22; font.weight: Font.Bold }
            MouseArea { anchors.fill: parent; enabled: pane.canGoBack; cursorShape: Qt.PointingHandCursor; onClicked: pane.offset -= 1 }
        }
        Text { anchors.centerIn: parent; text: pane.navLabel; color: pane.text; font.family: Pal.font; font.pixelSize: 18; font.weight: Font.Medium }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 6; width: 30; height: 30; radius: 15; anchors.verticalCenter: parent.verticalCenter
            color: pane.canGoFwd ? pane.blue : (pane.dark ? "#3a3a3c" : "#e5e5ea")
            Text { anchors.centerIn: parent; text: "›"; color: pane.canGoFwd ? "#ffffff" : pane.faint; font.pixelSize: 22; font.weight: Font.Bold }
            MouseArea { anchors.fill: parent; enabled: pane.canGoFwd; cursorShape: Qt.PointingHandCursor; onClicked: pane.offset += 1 }
        }
    }

    // ============================================================ Screen Time card
    Text { Layout.leftMargin: pane.pad; Layout.topMargin: 2; text: I18n.tr("Screen Time"); color: pane.dim; font.family: Pal.font; font.pixelSize: 20; font.weight: Font.Bold }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: stCol.implicitHeight + pane.pad * 2
        radius: pane.cardRadius; color: pane.cardColor
        border.width: pane.dark ? 0 : 1; border.color: Pal.separator
        ColumnLayout {
            id: stCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: pane.pad }
            spacing: 4
            Text {
                text: pane.selected >= 0 ? pane.dayName(pane.range[pane.selected].date) : pane.mode === "day" ? I18n.tr("Total") : I18n.tr("Daily Average")
                color: pane.dim; font.family: Pal.font; font.pixelSize: 16
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: pane.loaded && pane.totalSecs > 0 ? pane.dur(pane.shownSecs) : "—"; color: pane.text; font.family: Pal.font; font.pixelSize: 30; font.weight: Font.Bold }
                Item { Layout.fillWidth: true }
                Row {   // change since last week, when the week before was recorded
                    visible: !isNaN(pane.changePct)
                    spacing: 8
                    Rectangle { width: 22; height: 22; radius: 11; color: pane.dark ? "#48484a" : "#d1d1d6"; anchors.verticalCenter: parent.verticalCenter
                        Text { anchors.centerIn: parent; text: pane.changePct < 0 ? "↓" : "↑"; color: pane.dark ? "#1c1c1e" : "#ffffff"; font.pixelSize: 13; font.weight: Font.Bold } }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: (pane.changePct > 0 ? "+" : "") + pane.changePct + "% " + I18n.tr("from last week"); color: pane.dim; font.family: Pal.font; font.pixelSize: 15 }
                }
            }
            Chart {
                Layout.fillWidth: true; Layout.topMargin: 10
                maxV: pane.mode === "day" ? 3600 : pane.weekMax
                avg: pane.mode === "week" && pane.avgSecs > 0 ? pane.avgSecs : -1
                fmt: v => pane.axisSecs(v)
                sel: pane.selected
                labelStep: pane.mode === "day" ? 6 : 1
                tappable: pane.mode === "week"
                bars: {
                    if (pane.mode === "day") {
                        const h = pane.range[0].hours, out = [];
                        for (let i = 0; i < 24; i++) out.push({ label: (i < 10 ? "0" : "") + i, segs: [{ v: h[i] || 0, c: pane.blue }] });
                        return out;
                    }
                    return pane.range.map(d => {
                        const c = pane.catSecs(d), segs = [];
                        for (const cat of pane.cats) if (c[cat.id] > 0) segs.push({ v: c[cat.id], c: cat.color });
                        if (c[""] > 0) segs.push({ v: c[""], c: pane.otherColor });   // on top, gray, like the reference
                        return { label: pane.dayLetter(d.date), segs: segs };
                    });
                }
                onPicked: i => pane.selected = pane.selected === i ? -1 : i
            }
            RowLayout {   // legend: the three biggest categories
                Layout.fillWidth: true; Layout.topMargin: 6
                visible: pane.legend.length > 0
                Repeater {
                    model: pane.legend
                    delegate: Column {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true; Layout.alignment: index === 0 ? Qt.AlignLeft : index === 1 ? Qt.AlignHCenter : Qt.AlignRight
                        spacing: 2
                        Text { text: modelData.name; color: modelData.color; font.family: Pal.font; font.pixelSize: 17; font.weight: Font.Medium }
                        Text { text: pane.dur(modelData.secs); color: pane.text; font.family: Pal.font; font.pixelSize: 17 }
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.topMargin: 8; height: 1; color: pane.line }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: 6
                Text { text: I18n.tr("Total screen time"); color: pane.text; font.family: Pal.font; font.pixelSize: 17 }
                Item { Layout.fillWidth: true }
                Text { text: pane.dur(pane.totalSecs); color: pane.dim; font.family: Pal.font; font.pixelSize: 17 }
            }
        }
    }
    Text {
        Layout.leftMargin: pane.pad
        text: I18n.tr("Last update: today,") + " " + pane.loc().toString(pane.lastLoad, "h:mm ap")
        color: pane.dim; font.family: Pal.font; font.pixelSize: 15
    }

    // ============================================================ Most used
    Text { Layout.leftMargin: pane.pad; Layout.topMargin: 6; text: I18n.tr("Most Used"); color: pane.dim; font.family: Pal.font; font.pixelSize: 20; font.weight: Font.Bold }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: appsCol.implicitHeight
        radius: pane.cardRadius; color: pane.cardColor
        border.width: pane.dark ? 0 : 1; border.color: Pal.separator
        clip: true
        Column {
            id: appsCol
            width: parent.width
            Repeater {
                model: pane.topApps.slice(0, pane.moreApps ? 10 : 7)
                delegate: AppRow {
                    required property var modelData
                    required property int index
                    appId: modelData.id; value: modelData.n; maxValue: pane.topApps[0].n; valueText: pane.dur(modelData.n)
                    last: index === Math.min(pane.topApps.length, pane.moreApps ? 10 : 7) - 1 && pane.topApps.length <= 7
                }
            }
            Item {
                visible: pane.topApps.length === 0
                width: appsCol.width; height: 84
                Text {
                    anchors { fill: parent; margins: pane.pad }
                    verticalAlignment: Text.AlignVCenter; wrapMode: Text.Wrap
                    text: I18n.tr("No per-app data yet. It fills in as you use the PC, once the Dynamic Island is running with Screen Time tracking on.")
                    color: pane.dim; font.family: Pal.font; font.pixelSize: 15
                }
            }
            Item {
                visible: pane.topApps.length > 7
                width: appsCol.width; height: 52
                Text { x: pane.pad; anchors.verticalCenter: parent.verticalCenter; text: pane.moreApps ? I18n.tr("Show Less") : I18n.tr("Show More"); color: pane.blue; font.family: Pal.font; font.pixelSize: 19 }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pane.moreApps = !pane.moreApps }
            }
        }
    }

    // ============================================================ Pickups
    Text { Layout.leftMargin: pane.pad; Layout.topMargin: 6; text: I18n.tr("Pickups"); color: pane.dim; font.family: Pal.font; font.pixelSize: 20; font.weight: Font.Bold }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: pkCol.implicitHeight + pane.pad * 2
        radius: pane.cardRadius; color: pane.cardColor
        border.width: pane.dark ? 0 : 1; border.color: Pal.separator
        ColumnLayout {
            id: pkCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: pane.pad }
            spacing: 4
            Text { text: pane.mode === "day" || pane.selected >= 0 ? I18n.tr("Total") : I18n.tr("Daily Average"); color: pane.dim; font.family: Pal.font; font.pixelSize: 16 }
            Text {
                text: pane.mode === "day" || pane.selected >= 0 ? String(pane.sumOf(pane.chosen, d => d.pickups)) : String(Math.round(pane.avgOf(d => d.pickups)))
                color: pane.text; font.family: Pal.font; font.pixelSize: 30; font.weight: Font.Bold
            }
            Chart {
                visible: pane.mode === "week"
                Layout.fillWidth: true; Layout.topMargin: 10; Layout.preferredHeight: visible ? 176 : 0
                maxV: pane.niceMax(Math.max(pane.avgOf(d => d.pickups), ...pane.range.map(d => d.pickups)), [5, 10, 20, 40, 60, 80, 100, 150, 200, 300, 500])
                avg: pane.avgOf(d => d.pickups) > 0 ? pane.avgOf(d => d.pickups) : -1
                fmt: v => String(Math.round(v)); sel: pane.selected
                bars: pane.range.map(d => ({ label: pane.dayLetter(d.date), segs: [{ v: d.pickups, c: pane.cyan }] }))
                onPicked: i => pane.selected = pane.selected === i ? -1 : i
            }
            RowLayout {
                Layout.fillWidth: true; Layout.topMargin: 8
                visible: pane.mode === "week" && pane.selected < 0
                Column {
                    spacing: 2; Layout.fillWidth: true
                    Text { text: I18n.tr("Most Pickups"); color: pane.dim; font.family: Pal.font; font.pixelSize: 19 }
                    Text {
                        readonly property var best: pane.range.reduce((a, d) => d.pickups > a.pickups ? d : a, pane.range[0])
                        text: best.pickups > 0 ? pane.dayName(best.date).toLowerCase() + ": " + best.pickups : "—"
                        color: pane.text; font.family: Pal.font; font.pixelSize: 19
                    }
                }
                Column {
                    spacing: 2; Layout.alignment: Qt.AlignRight
                    Text { text: I18n.tr("Total Pickups"); color: pane.dim; font.family: Pal.font; font.pixelSize: 19 }
                    Text { text: String(pane.sumOf(pane.range, d => d.pickups)); color: pane.text; font.family: Pal.font; font.pixelSize: 19 }
                }
            }
            Text { visible: pane.topPick.length > 0; Layout.topMargin: 10; text: I18n.tr("Used After First Pickup"); color: pane.dim; font.family: Pal.font; font.pixelSize: 20; font.weight: Font.Bold }
            Rectangle { visible: pane.topPick.length > 0; Layout.fillWidth: true; Layout.topMargin: 4; height: 1; color: pane.line }
            Column {
                Layout.fillWidth: true; Layout.leftMargin: -pane.pad; Layout.rightMargin: -pane.pad
                Repeater {
                    model: pane.topPick.slice(0, pane.morePick ? 10 : 4)
                    delegate: AppRow {
                        required property var modelData
                        required property int index
                        appId: modelData.id; value: modelData.n; maxValue: pane.topPick[0].n; valueText: String(modelData.n); barColor: pane.cyan
                        last: index === Math.min(pane.topPick.length, pane.morePick ? 10 : 4) - 1 && pane.topPick.length <= 4
                    }
                }
            }
            Text {
                visible: pane.topPick.length > 4; Layout.topMargin: 6
                text: pane.morePick ? I18n.tr("Show Less") : I18n.tr("Show More"); color: pane.blue; font.family: Pal.font; font.pixelSize: 19
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pane.morePick = !pane.morePick }
            }
        }
    }

    // ============================================================ Notifications
    Text { Layout.leftMargin: pane.pad; Layout.topMargin: 6; text: I18n.tr("Notifications"); color: pane.dim; font.family: Pal.font; font.pixelSize: 20; font.weight: Font.Bold }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: ntCol.implicitHeight + pane.pad * 2
        radius: pane.cardRadius; color: pane.cardColor
        border.width: pane.dark ? 0 : 1; border.color: Pal.separator
        ColumnLayout {
            id: ntCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: pane.pad }
            spacing: 4
            Text { text: pane.mode === "day" || pane.selected >= 0 ? I18n.tr("Total") : I18n.tr("Daily Average"); color: pane.dim; font.family: Pal.font; font.pixelSize: 16 }
            Text {
                text: pane.mode === "day" || pane.selected >= 0 ? String(pane.sumOf(pane.chosen, d => d.notifs)) : String(Math.round(pane.avgOf(d => d.notifs)))
                color: pane.text; font.family: Pal.font; font.pixelSize: 30; font.weight: Font.Bold
            }
            Chart {
                visible: pane.mode === "week"
                Layout.fillWidth: true; Layout.topMargin: 10; Layout.preferredHeight: visible ? 176 : 0
                maxV: pane.niceMax(Math.max(pane.avgOf(d => d.notifs), ...pane.range.map(d => d.notifs)), [10, 20, 40, 70, 100, 140, 200, 300, 500, 1000])
                avg: pane.avgOf(d => d.notifs) > 0 ? pane.avgOf(d => d.notifs) : -1
                fmt: v => String(Math.round(v)); sel: pane.selected
                bars: pane.range.map(d => ({ label: pane.dayLetter(d.date), segs: [{ v: d.notifs, c: pane.red }] }))
                onPicked: i => pane.selected = pane.selected === i ? -1 : i
            }
            Rectangle { visible: pane.topNotif.length > 0; Layout.fillWidth: true; Layout.topMargin: 8; height: 1; color: pane.line }
            Column {
                Layout.fillWidth: true; Layout.leftMargin: -pane.pad; Layout.rightMargin: -pane.pad
                Repeater {
                    model: pane.topNotif.slice(0, pane.moreNotif ? 10 : 4)
                    delegate: AppRow {
                        required property var modelData
                        required property int index
                        appId: modelData.id; value: modelData.n; maxValue: pane.topNotif[0].n; valueText: String(modelData.n); dot: true
                        last: index === Math.min(pane.topNotif.length, pane.moreNotif ? 10 : 4) - 1 && pane.topNotif.length <= 4
                    }
                }
            }
            Text {
                visible: pane.topNotif.length > 4; Layout.topMargin: 6
                text: pane.moreNotif ? I18n.tr("Show Less") : I18n.tr("Show More"); color: pane.blue; font.family: Pal.font; font.pixelSize: 19
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pane.moreNotif = !pane.moreNotif }
            }
        }
    }

    // ============================================================ tracking switch (the island's tracker)
    Card {
        ToggleRow {
            section: "island"; key: "trackScreenTime"; def: true; separator: false
            title: I18n.tr("Track PC Screen Time")
            subtitle: I18n.tr("Counts active time, pickups and notifications per app. Pauses after 60 s without input.")
        }
    }
}
