import Quickshell.Io
import QtQuick

// One request to the Airdrop daemon (plain HTTP over its Unix socket, through curl). Destroys itself when done.
Process {
    id: p
    property var cb: null
    property var fail: null
    property bool handled: false
    function finish(o, msg) {
        if (handled) return;
        handled = true;
        if (o && !o.error) { if (cb) cb(o); }
        else if (fail) fail((o && o.error) || msg || "Sin respuesta del servicio");
    }
    stdout: StdioCollector {
        onStreamFinished: { let o = null; try { o = JSON.parse(text); } catch (e) {} p.finish(o, ""); }
    }
    onExited: code => { if (code !== 0) p.finish(null, "Sin respuesta del servicio"); p.destroy(2000); }
}
