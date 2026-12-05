.pragma library
.import QtQuick.LocalStorage 2.0 as Sql
// Offline cache: last good view-model per (profile, card, period), plus last alert counts.

var db = null;

function open() {
    if (db) return db;
    db = Sql.LocalStorage.openDatabaseSync("OdooPulse", "1.0", "Odoo Pulse offline cache", 4 * 1024 * 1024);
    db.transaction(function (tx) {
        tx.executeSql("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT, ts INTEGER)");
    });
    return db;
}

function put(key, value) {
    try {
        open().transaction(function (tx) {
            tx.executeSql("INSERT OR REPLACE INTO kv (k, v, ts) VALUES (?, ?, ?)",
                          [key, JSON.stringify(value), Date.now()]);
        });
    } catch (e) { console.warn("OdooPulse cache write failed:", e); }
}

function get(key) {
    var out = null;
    try {
        open().readTransaction(function (tx) {
            var rs = tx.executeSql("SELECT v, ts FROM kv WHERE k = ?", [key]);
            if (rs.rows.length) out = { value: JSON.parse(rs.rows.item(0).v), ts: rs.rows.item(0).ts };
        });
    } catch (e) { console.warn("OdooPulse cache read failed:", e); }
    return out;
}

function clearPrefix(prefix) {
    try {
        open().transaction(function (tx) { tx.executeSql("DELETE FROM kv WHERE k LIKE ?", [prefix + "%"]); });
    } catch (e) { /* ignore */ }
}
