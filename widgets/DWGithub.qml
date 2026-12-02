import QtQuick
import QtQuick.Effects
import Quickshell.Io
import "../"

// GitHub (medium): profile, day streak and 30 weeks of contributions. Click it to connect.
// With "Use my GitHub CLI login" the widget asks `gh api graphql` (nothing is read until you choose it) and shows the full
// heatmap; with just a username it shows the public profile only (the contribution graph needs a login).
DWCard {
    id: w
    readonly property bool useGh: cv("gh", false)
    readonly property string login: cv("login", "")
    readonly property bool configured: useGh || login !== ""
    property var d: null
    property string status: ""
    readonly property int weeks: 30
    readonly property var levelC: vib ? [Qt.rgba(1,1,1,0.141), Qt.rgba(1,1,1,0.353), Qt.rgba(1,1,1,0.549), Qt.rgba(1,1,1,0.765), Qt.rgba(1,1,1,0.961)]
                                      : dk ? ["#2c2c2e", "#0e4429", "#006d32", "#26a641", "#39d353"] : ["#ebedf0", "#9be9a8", "#40c463", "#30a14e", "#216e39"]
    readonly property var lvlMap: ({ NONE: 0, FIRST_QUARTILE: 1, SECOND_QUARTILE: 2, THIRD_QUARTILE: 3, FOURTH_QUARTILE: 4 })

    Process {
        id: q
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.avatar_url !== undefined) {   // public REST profile
                        w.d = { name: j.name || j.login, login: j.login, repos: j.public_repos, followers: j.followers, avatar: j.avatar_url, levels: [], counts: [], total: 0, streak: 0 };
                    } else {
                        const u = j.data.user || j.data.viewer, cal = u.contributionsCollection.contributionCalendar;
                        const all = [], lv = [];
                        for (const wk of cal.weeks) for (const dd of wk.contributionDays) all.push(dd);
                        for (const wk of cal.weeks.slice(-w.weeks)) for (const dd of wk.contributionDays) lv.push(w.lvlMap[dd.contributionLevel] || 0);
                        let s = 0, i = all.length - 1;
                        if (i >= 0 && all[i].contributionCount === 0) i--;
                        for (; i >= 0 && all[i].contributionCount > 0; i--) s++;
                        w.d = { name: u.name || u.login, login: u.login, repos: u.repositories.totalCount, followers: u.followers.totalCount, avatar: u.avatarUrl,
                                levels: lv, counts: all.map(x => x.contributionCount), total: cal.totalContributions, streak: s };
                    }
                    w.status = "";
                } catch (e) { w.status = "Couldn't load GitHub"; }
            }
        }
    }
    function refresh() {
        if (!configured) return;
        if (useGh) {
            const who = login !== "" && /^[A-Za-z0-9-]+$/.test(login) ? 'user(login:"' + login + '")' : "viewer";
            q.command = ["gh", "api", "graphql", "-f", "query={ " + who + " { login name avatarUrl followers { totalCount } repositories(ownerAffiliations: OWNER) { totalCount } contributionsCollection { contributionCalendar { totalContributions weeks { contributionDays { contributionCount contributionLevel } } } } } }"];
        } else q.command = ["curl", "-s", "--max-time", "20", "https://api.github.com/users/" + encodeURIComponent(login)];
        q.running = true;
    }
    onConfiguredChanged: { d = null; refresh(); }
    onUseGhChanged: { d = null; refresh(); }
    onLoginChanged: { d = null; refresh(); }
    Component.onCompleted: refresh()
    Timer { interval: 1800000; running: w.configured; repeat: true; onTriggered: w.refresh() }

    // ---- not connected / loading
    Item {
        visible: w.d === null
        anchors.fill: parent
        DWText { x: 16; y: 40; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; kind: "semibold"; font.pixelSize: 15; color: w.fg
                 text: w.configured ? (w.status !== "" ? w.status : "Loading GitHub…") : "Connect GitHub" }
        DWText { visible: !w.configured; x: 16; y: 64; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: w.fg2; text: "Sign in with the GitHub CLI, or just type a username" }
        Row {
            visible: !w.configured
            y: 92; anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
            Rectangle { width: 156; height: 30; radius: 9; color: w.blue
                DWText { anchors.centerIn: parent; text: "Use my GitHub CLI login"; kind: "semibold"; font.pixelSize: 11; color: w.onAccent }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.saveCfg("gh", true) } }
            Rectangle { width: 120; height: 30; radius: 9; color: w.fill
                DWText { anchors.centerIn: parent; text: "Type a username"; kind: "semibold"; font.pixelSize: 11; color: w.fg }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: who.open("") } }
        }
        MouseArea { anchors.fill: parent; visible: w.configured; onClicked: who.open(w.login) }   // retry / change
    }

    // ---- profile + heatmap
    Item {
        visible: w.d !== null
        anchors.fill: parent
        Rectangle { x: 16; y: 16; width: 34; height: 34; radius: 17; color: w.fill }
        Image { id: av; visible: false; x: 16; y: 16; width: 34; height: 34; asynchronous: true; fillMode: Image.PreserveAspectCrop; source: w.d ? w.d.avatar : "" }
        Item { id: avMask; x: 16; y: 16; width: 34; height: 34; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: 17 } }
        MultiEffect { x: 16; y: 16; width: 34; height: 34; source: av; visible: av.status === Image.Ready; maskEnabled: true; maskSource: avMask; saturation: w.vib ? -1 : 0 }

        DWText { x: 59; y: 17; width: w.width - 59 - 16 - 70; text: w.d ? w.d.name : ""; kind: "semibold"; font.pixelSize: 13; color: w.fg }
        DWText { x: 59; y: 34; width: w.width - 59 - 16 - 70; font.pixelSize: 11; color: w.fg2; text: w.d ? "@" + w.d.login + " · " + w.d.repos + " repos · " + w.d.followers + " followers" : "" }
        MouseArea { x: 16; y: 16; width: w.width - 32 - 70; height: 36; cursorShape: Qt.PointingHandCursor; onClicked: Qt.openUrlExternally("https://github.com/" + w.d.login) }

        DWText { id: streakN; visible: w.d && w.d.levels.length > 0; x: w.width - 16 - 70; y: 12; width: 70; horizontalAlignment: Text.AlignRight; text: w.d ? w.d.streak : ""; kind: "semibold"; font.pixelSize: 22; color: w.fg }
        Canvas {
            visible: streakN.visible
            x: w.width - 16 - streakN.contentWidth - 15; y: 18; width: 13; height: 13
            property color c: w.orange
            onCChanged: requestPaint()
            onPaint: {
                const g = getContext("2d"), k = 13 / 24;
                g.reset(); g.fillStyle = c; g.beginPath();
                g.moveTo(12 * k, 2 * k);
                g.bezierCurveTo(12.5 * k, 6 * k, 19 * k, 8.5 * k, 19 * k, 14.5 * k);
                g.bezierCurveTo(19 * k, 18.6 * k, 15.9 * k, 22 * k, 12 * k, 22 * k);
                g.bezierCurveTo(8.1 * k, 22 * k, 5 * k, 18.9 * k, 5 * k, 15 * k);
                g.bezierCurveTo(5 * k, 11.5 * k, 7.5 * k, 9.5 * k, 8.5 * k, 7.5 * k);
                g.bezierCurveTo(9 * k, 10 * k, 10.2 * k, 11 * k, 11 * k, 11.2 * k);
                g.bezierCurveTo(10.6 * k, 7.5 * k, 11.2 * k, 4.5 * k, 12 * k, 2 * k);
                g.closePath(); g.fill();
            }
        }
        DWText { visible: streakN.visible; x: w.width - 16 - 70; y: 39; width: 70; horizontalAlignment: Text.AlignRight; text: "day streak"; font.pixelSize: 11; color: w.fg2 }

        readonly property real gap: 2.2
        readonly property real cell: (w.width - 32 - gap * (w.weeks - 1)) / w.weeks
        Repeater {
            model: w.d ? w.d.levels : []
            delegate: Rectangle {
                required property int modelData
                required property int index
                x: 16 + Math.floor(index / 7) * (parent.cell + parent.gap); y: 60 + (index % 7) * (parent.cell + parent.gap)
                width: parent.cell; height: parent.cell; radius: 2
                color: w.levelC[modelData]
                border.width: w.d && index === w.d.levels.length - 1 ? 1.2 : 0; border.color: w.fg
            }
        }
        readonly property real fy: 60 + 7 * cell + 6 * gap + 6
        DWText { visible: w.d && w.d.levels.length > 0; x: 16; y: parent.fy; width: w.width * 0.66; font.pixelSize: 11; color: w.fg2
                 text: w.d ? w.d.total.toLocaleString(Qt.locale("en_US"), "f", 0) + " contributions in the last year" : "" }
        DWText { visible: w.d && w.d.levels.length > 0; x: w.width - 16 - w.width * 0.34; y: parent.fy; width: w.width * 0.34; horizontalAlignment: Text.AlignRight; font.pixelSize: 11; color: w.fg2
                 text: w.d && w.d.counts.length ? w.d.counts[w.d.counts.length - 1] + " today" : "" }
        DWText { visible: w.d && w.d.levels.length === 0; x: 16; y: 80; width: w.width - 32; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: w.fg2
                 text: "Public profile only: the contribution graph needs the GitHub CLI login." }
    }
    DWInput { id: who; card: w; x: 16; y: 124; width: w.width - 32; placeholder: "GitHub username (empty = my CLI login)"
        onSubmitted: t => { t = t.trim(); if (t === "") w.saveCfg("gh", true); else w.saveCfg("login", t); } z: 2 }
}
