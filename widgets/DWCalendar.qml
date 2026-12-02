import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// Calendar (medium): weekday + date + next two events on the left, the month on the right.
// Events come from an iCal (.ics) link: click the left side to paste one. Repeats (daily, weekly on chosen days,
// monthly, yearly) are expanded for the next two weeks; unusual rules may be missed, like the original.
DWCard {
    id: w
    SystemClock { id: clk; precision: SystemClock.Minutes }
    readonly property var now: clk.date
    readonly property var today: new Date(now.getFullYear(), now.getMonth(), now.getDate())
    readonly property var loc: Qt.locale()
    readonly property int first: loc.firstDayOfWeek === 7 ? 0 : loc.firstDayOfWeek   // 0 = Sunday, like Date.getDay()
    readonly property string ics: cv("ics", "")
    property var events: []
    property string status: ""
    readonly property var colors: [blue, green, purple, orange]

    // ---- iCal parsing
    function parseDt(v, params) {
        v = v.trim();
        if (/^\d{8}$/.test(v)) return { d: new Date(+v.slice(0, 4), +v.slice(4, 6) - 1, +v.slice(6, 8)), all: true };
        const m = v.match(/^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z?)$/);
        if (!m) return null;
        const s = m[6] ? +m[6] : 0;
        return { d: m[7] ? new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], s)) : new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], s), all: false };
    }
    function parseIcs(txt) {
        txt = txt.replace(/\r?\n[ \t]/g, "");
        const out = [], horizon = new Date(today.getTime() + 15 * 864e5);
        const blocks = txt.split("BEGIN:VEVENT").slice(1);
        for (const b of blocks) {
            const body = b.split("END:VEVENT")[0];
            const p = {};
            for (const line of body.split(/\r?\n/)) {
                const ci = line.indexOf(":"); if (ci < 0) continue;
                const head = line.slice(0, ci).split(";");
                p[head[0].toUpperCase()] = { params: head.slice(1).join(";"), value: line.slice(ci + 1) };
            }
            if (!p.DTSTART) continue;
            const st = parseDt(p.DTSTART.value, p.DTSTART.params);
            if (!st) continue;
            const en = p.DTEND ? parseDt(p.DTEND.value, p.DTEND.params) : null;
            const dur = en ? en.d.getTime() - st.d.getTime() : (st.all ? 864e5 : 0);
            const title = (p.SUMMARY ? p.SUMMARY.value : "(No title)").replace(/\\,/g, ",").replace(/\\n/g, " ").replace(/\;/g, ";");
            const add = (d) => out.push({ title: title, s: d, e: new Date(d.getTime() + dur), all: st.all, c: 0 });
            if (!p.RRULE) { if (st.d < horizon && new Date(st.d.getTime() + dur) > today) add(st.d); continue; }
            const r = {};
            for (const kv of p.RRULE.value.split(";")) { const q = kv.split("="); r[q[0]] = q[1]; }
            const itv = r.INTERVAL ? +r.INTERVAL : 1;
            const until = r.UNTIL ? parseDt(r.UNTIL.length === 8 ? r.UNTIL : r.UNTIL, "") : null;
            const bd = r.BYDAY ? r.BYDAY.split(",").map(x => ["SU", "MO", "TU", "WE", "TH", "FR", "SA"].indexOf(x.slice(-2))) : null;
            const sd0 = new Date(st.d.getFullYear(), st.d.getMonth(), st.d.getDate());
            for (let day = new Date(today.getTime() - 864e5); day < horizon; day = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1)) {
                if (day < sd0) continue;
                if (until && day > until.d) break;
                const dd = Math.round((day - sd0) / 864e5);
                let hit = false;
                if (r.FREQ === "DAILY") hit = dd % itv === 0;
                else if (r.FREQ === "WEEKLY") hit = Math.floor(dd / 7) % itv === 0 && (bd ? bd.indexOf(day.getDay()) >= 0 : day.getDay() === sd0.getDay());
                else if (r.FREQ === "MONTHLY") hit = day.getDate() === sd0.getDate() && ((day.getFullYear() - sd0.getFullYear()) * 12 + day.getMonth() - sd0.getMonth()) % itv === 0;
                else if (r.FREQ === "YEARLY") hit = day.getDate() === sd0.getDate() && day.getMonth() === sd0.getMonth() && (day.getFullYear() - sd0.getFullYear()) % itv === 0;
                if (hit) add(st.all ? day : new Date(day.getFullYear(), day.getMonth(), day.getDate(), st.d.getHours(), st.d.getMinutes(), st.d.getSeconds()));
            }
        }
        events = out;
    }
    readonly property var upcoming: {
        const end = new Date(today.getTime() + 2 * 864e5);
        return events.filter(e => e.e > now && e.s < end).sort((a, b) => {
            const da = new Date(a.s.getFullYear(), a.s.getMonth(), a.s.getDate()) - new Date(b.s.getFullYear(), b.s.getMonth(), b.s.getDate());
            return da !== 0 ? da : (a.all === b.all ? a.s - b.s : (a.all ? -1 : 1));
        }).slice(0, 2);
    }
    function when(e) {
        const sd = new Date(e.s.getFullYear(), e.s.getMonth(), e.s.getDate());
        const day = sd <= today ? "" : sd.getTime() === today.getTime() + 864e5 ? "Tomorrow, " : loc.dayName(e.s.getDay(), Locale.ShortFormat) + ", ";
        if (e.all) return sd <= today ? "All day" : day + "all day";
        let t = Qt.formatTime(e.s, loc.timeFormat(Locale.ShortFormat));
        if (sd <= today && e.e > e.s && e.e.getDate() === e.s.getDate()) t += " – " + Qt.formatTime(e.e, loc.timeFormat(Locale.ShortFormat));
        return day + t;
    }
    Process {
        id: fetch
        stdout: StdioCollector { onStreamFinished: { w.status = ""; if (text.indexOf("BEGIN:VCALENDAR") >= 0) w.parseIcs(text); else w.status = "Couldn't read calendar"; } }
    }
    function refresh() { if (ics !== "") { fetch.command = ["curl", "-sL", "--max-time", "20", ics]; fetch.running = true; } else events = []; }
    onIcsChanged: refresh()
    Component.onCompleted: refresh()
    Timer { interval: 900000; running: w.ics !== ""; repeat: true; onTriggered: w.refresh() }

    // ---- left: weekday, date, events
    readonly property real leftW: 122
    DWText { x: 16; y: 14; width: w.leftW; text: w.loc.dayName(w.today.getDay(), Locale.LongFormat).toUpperCase(); kind: "semibold"; font.pixelSize: 11; color: w.red }
    DWText { x: 14; y: 24; width: w.leftW; text: w.today.getDate(); kind: "light"; font.pixelSize: 38; color: w.fg }

    DWText {
        visible: w.upcoming.length === 0
        x: 16; y: 80; width: w.leftW
        text: w.ics !== "" ? (w.status !== "" ? w.status : "No more events today") : "No calendar linked"
        font.pixelSize: 11; color: w.fg2
    }
    DWText { visible: w.ics === "" ; x: 16; y: 95; width: w.leftW; text: "Click to add one"; kind: "semibold"; font.pixelSize: 11; color: w.blue }
    Repeater {
        model: w.upcoming
        delegate: Item {
            required property var modelData
            required property int index
            y: 80 + index * 34
            Rectangle { x: 16; y: 1; width: 3; height: 26; radius: 1.5; color: w.colors[modelData.c % 4] }
            DWText { x: 24; y: -1; width: w.leftW - 8; text: modelData.title; kind: "semibold"; font.pixelSize: 13; color: w.fg }
            DWText { x: 24; y: 15; width: w.leftW - 8; text: w.when(modelData); font.pixelSize: 11; color: w.fg2 }
        }
    }
    MouseArea {   // click the left side: paste / replace the calendar link
        x: 0; y: 0; width: w.leftW + 16; height: parent.height
        cursorShape: Qt.PointingHandCursor
        onClicked: link.open(w.ics)
    }

    // ---- right: the month
    readonly property real gx: 16 + leftW + 12
    readonly property real gw: width - 16 - gx
    readonly property real cw: gw / 7
    readonly property int lead: (new Date(today.getFullYear(), today.getMonth(), 1).getDay() - first + 7) % 7
    readonly property int dim: new Date(today.getFullYear(), today.getMonth() + 1, 0).getDate()
    readonly property int rows: Math.ceil((lead + dim) / 7)
    readonly property real rowH: Math.min(17, (height - 16 - 50) / rows)
    DWText { x: w.gx + w.cw * 0.5 - 4; y: 14; width: w.gw; text: w.loc.monthName(w.today.getMonth(), Locale.LongFormat).toUpperCase(); kind: "semibold"; font.pixelSize: 11; color: w.red }
    Repeater {
        model: 7
        delegate: DWText {
            required property int index
            x: w.gx + w.cw * index; y: 32; width: w.cw; horizontalAlignment: Text.AlignHCenter
            text: w.loc.dayName((w.first + index) % 7, Locale.NarrowFormat).charAt(0).toUpperCase()
            kind: "semibold"; font.pixelSize: 11; color: w.fg2
        }
    }
    Repeater {
        model: w.rows * 7
        delegate: Item {
            required property int index
            readonly property var d: new Date(w.today.getFullYear(), w.today.getMonth(), 1 + index - w.lead)
            readonly property bool isToday: d.getTime() === w.today.getTime()
            readonly property bool inMonth: d.getMonth() === w.today.getMonth()
            x: w.gx + w.cw * (index % 7); y: 50 + w.rowH * Math.floor(index / 7); width: w.cw; height: w.rowH
            Rectangle {
                visible: isToday; anchors.centerIn: parent
                width: Math.min(w.cw, w.rowH); height: width; radius: width / 2; color: w.red
            }
            DWText {
                anchors.centerIn: parent
                text: d.getDate()
                kind: isToday ? "bold" : "semibold"; font.pixelSize: 11
                color: isToday ? w.onAccent : inMonth ? w.fg : Qt.rgba(w.fg2.r, w.fg2.g, w.fg2.b, 0.43)
            }
        }
    }

    DWInput {
        id: link
        card: w
        x: 16; y: 112; width: w.width - 32
        placeholder: "Paste your calendar's .ics link (empty removes it)"
        onSubmitted: t => w.saveCfg("ics", t.trim())
        z: 2
    }
}
