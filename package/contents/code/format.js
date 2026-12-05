.pragma library
// Number / money formatting that follows the Qt locale (digits, separators) and the Odoo currency.

function num(n, prec, locale) {
    if (locale && typeof Number.prototype.toLocaleString === "function") {
        try { return Number(n).toLocaleString(locale, "f", prec); } catch (e) { /* node / tests */ }
    }
    return Number(n).toFixed(prec);
}

// 1234 → 1.2K, 1250000 → 1.3M (locale digits)
function compact(v, locale) {
    var a = Math.abs(v), d = 1, s = "";
    if (a >= 1e9) { d = 1e9; s = "B"; }
    else if (a >= 1e6) { d = 1e6; s = "M"; }
    else if (a >= 1e4) { d = 1e3; s = "K"; }
    var n = v / d;
    var prec = d === 1 ? 0 : (Math.abs(n) < 100 ? 1 : 0);
    return num(n, prec, locale) + s;
}

function money(v, currency, useCompact, locale) {
    if (v === null || v === undefined || isNaN(v)) return "—";
    var body = useCompact ? compact(v, locale) : num(v, Math.abs(v) >= 1000 ? 0 : 2, locale);
    var sym = (currency && currency.symbol) || "";
    if (!sym) return body;
    return (currency.position === "before") ? sym + " " + body : body + " " + sym;
}

function integer(v, locale) {
    if (v === null || v === undefined) return "—";
    return num(v, 0, locale);
}

// ratio → "+12.4%" ; null → null (caller shows "new")
function percent(r, locale) {
    if (r === null || r === undefined || isNaN(r)) return null;
    var p = r * 100;
    return (p > 0 ? "+" : p < 0 ? "−" : "") + num(Math.abs(p), Math.abs(p) < 10 ? 1 : 0, locale) + "%";
}

function relativeTime(ts, now) {
    // returns {n, unit}  unit: "now" | "min" | "hour" | "day"
    var s = Math.max(0, Math.round(((now || Date.now()) - ts) / 1000));
    if (s < 60) return { n: 0, unit: "now" };
    if (s < 3600) return { n: Math.round(s / 60), unit: "min" };
    if (s < 86400) return { n: Math.round(s / 3600), unit: "hour" };
    return { n: Math.round(s / 86400), unit: "day" };
}
