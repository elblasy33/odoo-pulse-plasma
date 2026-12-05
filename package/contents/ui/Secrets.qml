import QtQuick
import org.kde.plasma.plasma5support as P5Support

// KWallet access through contents/code/wallet.sh (kwallet-query + kdialog).
// The secret only travels through stdout on read and is never written to the applet configuration.
Item {
    id: secrets
    visible: false

    property var _pending: ({})
    property int _seq: 0
    readonly property string _script: Qt.resolvedUrl("../code/wallet.sh").toString().replace(/^file:\/\//, "")

    function _quote(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }

    function _run(args, cb) {
        _seq++;
        // the trailing comment makes every invocation a distinct data source
        const cmd = "sh " + _quote(_script) + " " + args.map(_quote).join(" ") + " #" + _seq;
        _pending[cmd] = cb;
        exec.connectSource(cmd);
    }

    // cb(enabled: bool)
    function status(cb) { _run(["status"], (code, out) => cb(out.trim() === "enabled")); }
    // cb(secret: string, found: bool)
    function read(entry, cb) { _run(["read", entry], (code, out) => cb(code === 0 ? out : "", code === 0)); }
    // cb(code)  0 saved, 3 cancelled, other = error
    function store(entry, title, prompt, cb) { _run(["store", entry, title, prompt], (code) => cb(code)); }
    function remove(entry, cb) { _run(["delete", entry], (code) => { if (cb) cb(code); }); }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            const cb = secrets._pending[source];
            delete secrets._pending[source];
            disconnectSource(source);
            if (cb) cb(data["exit code"], data["stdout"] || "", data["stderr"] || "");
        }
    }
}
