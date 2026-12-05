.pragma library
// Period maths for the dashboard. Pure functions, no Qt dependency (also runs under node for tests).
//
// Every period is "to-date" and compared like-for-like with the previous one:
//   today  : 00:00 → now          vs  yesterday 00:00 → yesterday at the same clock time
//   week   : week start → now     vs  previous week start → same offset
//   month  : 1st 00:00 → now      vs  previous month 1st → same day/time (clamped to month length)

function pad(n) { return (n < 10 ? "0" : "") + n; }

function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }

function addDays(d, n) { var r = new Date(d.getTime()); r.setDate(r.getDate() + n); return r; }

// Odoo datetime fields are stored in UTC: "YYYY-MM-DD HH:MM:SS"
function toOdooDatetime(d) {
    return d.getUTCFullYear() + "-" + pad(d.getUTCMonth() + 1) + "-" + pad(d.getUTCDate()) + " "
        + pad(d.getUTCHours()) + ":" + pad(d.getUTCMinutes()) + ":" + pad(d.getUTCSeconds());
}

// Odoo date fields are naive local dates: "YYYY-MM-DD"
function toOdooDate(d) {
    return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

function parseOdooDatetimeUtc(s) {
    // "YYYY-MM-DD HH:MM:SS" (UTC) or "YYYY-MM-DD" → Date
    var m = /^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2})(?::(\d{2}))?)?/.exec(s || "");
    if (!m) return null;
    if (m[4] === undefined) return new Date(+m[1], +m[2] - 1, +m[3]);
    return new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0)));
}

// firstDayOfWeek: 0 = Sunday … 6 = Saturday (Qt.locale().firstDayOfWeek uses 1=Mon…7=Sun; caller converts)
function compute(kind, now, firstDayOfWeek) {
    now = now || new Date();
    var fdw = (firstDayOfWeek === undefined) ? 1 : firstDayOfWeek;
    var start, prevStart, prevEnd, granularity, bucketCount;
    var today = startOfDay(now);
    var elapsed;

    if (kind === "today") {
        start = today;
        prevStart = addDays(today, -1);
        prevEnd = new Date(now.getTime() - 24 * 3600 * 1000);
        granularity = "hour";
        bucketCount = 24;
    } else if (kind === "week") {
        var diff = (today.getDay() - fdw + 7) % 7;
        start = addDays(today, -diff);
        prevStart = addDays(start, -7);
        prevEnd = new Date(now.getTime() - 7 * 24 * 3600 * 1000);
        granularity = "day";
        bucketCount = 7;
    } else { // month
        start = new Date(now.getFullYear(), now.getMonth(), 1);
        prevStart = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        var prevMonthLen = new Date(now.getFullYear(), now.getMonth(), 0).getDate();
        elapsed = now.getTime() - start.getTime();
        prevEnd = new Date(Math.min(prevStart.getTime() + elapsed,
                                    prevStart.getTime() + prevMonthLen * 24 * 3600 * 1000));
        granularity = "day";
        bucketCount = new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate();
        kind = "month";
    }

    var buckets = [];
    for (var i = 0; i < bucketCount; i++) {
        var b = granularity === "hour" ? new Date(start.getTime() + i * 3600 * 1000) : addDays(start, i);
        buckets.push({ key: bucketKey(b, granularity), start: b, future: b.getTime() > now.getTime() });
    }

    return {
        kind: kind,
        now: now,
        today: today,
        start: start, end: now,
        prevStart: prevStart, prevEnd: prevEnd,
        granularity: granularity,
        buckets: buckets
    };
}

function bucketKey(d, granularity) {
    var k = d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
    return granularity === "hour" ? k + " " + pad(d.getHours()) : k;
}

// Domain fragment for a date/datetime field over [from, to)
function rangeDomain(field, from, to, isDate) {
    if (isDate)
        return [[field, ">=", toOdooDate(from)], [field, "<=", toOdooDate(to)]];
    return [[field, ">=", toOdooDatetime(from)], [field, "<", toOdooDatetime(to)]];
}

// Place grouped rows (normalized: {start: Date, value}) into the period's buckets
function fillBuckets(period, rows) {
    var map = {};
    for (var i = 0; i < rows.length; i++) {
        if (!rows[i].start) continue;
        var k = bucketKey(rows[i].start, period.granularity);
        map[k] = (map[k] || 0) + (rows[i].value || 0);
    }
    return period.buckets.map(function (b) {
        return b.future ? null : (map[b.key] || 0);
    });
}

function growth(current, previous) {
    if (!previous) return current ? null : 0; // null = "new" (no base to compare to)
    return (current - previous) / Math.abs(previous);
}
