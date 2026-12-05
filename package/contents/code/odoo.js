.pragma library
// OdooAdapter — one client for Odoo 14 … 20+.
//
//  * Transport : JSON-2  (POST /json/2/<model>/<method>, bearer API key)  — Odoo 19+
//                JSON-RPC (POST /jsonrpc, execute_kw)                     — Odoo ≤ 18 and fallback
//  * Grouping  : formatted_read_group (19+, saas~18.4+) or legacy read_group(fields, lazy=False),
//                normalized to one row shape; switches automatically on "method missing / bad args".
//  * Probing   : model existence (ir.model) + read access (has_access / check_access_rights / search)
//  * Links     : /odoo/action-<xmlid> (17.2+) or /web#action=<xmlid> (older)
//
// Plain JavaScript (ES2016) + XMLHttpRequest + Promise, so the same file runs in QML and in node tests.

var Kind = {
    AUTH: "auth",
    ACCESS: "access",
    MISSING_MODEL: "missing_model",
    MISSING_METHOD: "missing_method",
    BAD_ARGS: "bad_args",
    NETWORK: "network",
    TIMEOUT: "timeout",
    SERVER: "server",
    CONFIG: "config"
};

function OdooError(kind, message, detail) {
    this.kind = kind;
    this.message = message || kind;
    this.detail = detail || "";
}
OdooError.prototype.toString = function () { return "[" + this.kind + "] " + this.message; };

function isOdooError(e) { return e && typeof e === "object" && "kind" in e && "detail" in e; }

// ───────────────────────────── HTTP ─────────────────────────────

var DEFAULT_TIMEOUT = 30000;

function httpPost(url, body, headers, timeoutMs) {
    return new Promise(function (resolve, reject) {
        var xhr = new XMLHttpRequest();
        var done = false;
        xhr.open("POST", url);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.setRequestHeader("Accept", "application/json");
        for (var h in (headers || {}))
            xhr.setRequestHeader(h, headers[h]);
        try { xhr.timeout = timeoutMs || DEFAULT_TIMEOUT; } catch (e) { /* not supported everywhere */ }
        xhr.ontimeout = function () {
            if (done) return; done = true;
            reject(new OdooError(Kind.TIMEOUT, "Request timed out", url));
        };
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== 4 || done) return;
            done = true;
            if (xhr.status === 0) {
                reject(new OdooError(Kind.NETWORK, "Server unreachable", url));
                return;
            }
            var json = null;
            try { json = JSON.parse(xhr.responseText); } catch (e) { /* non-JSON (HTML error page) */ }
            resolve({ status: xhr.status, json: json, text: xhr.responseText });
        };
        xhr.send(JSON.stringify(body));
    });
}

function jsonRpc(url, params, timeoutMs) {
    return httpPost(url, { jsonrpc: "2.0", method: "call", params: params, id: Math.floor(Math.random() * 1e9) },
                    {}, timeoutMs).then(function (res) {
        if (!res.json) {
            if (res.status === 404) throw new OdooError(Kind.MISSING_METHOD, "Endpoint not found", url);
            throw new OdooError(Kind.SERVER, "HTTP " + res.status, (res.text || "").slice(0, 300));
        }
        if (res.json.error) throw mapRpcError(res.json.error);
        return res.json.result;
    });
}

function mapRpcError(err) {
    var data = err.data || {};
    var name = data.name || "";
    var msg = data.message || err.message || "Odoo error";
    if (/AccessDenied|SessionExpired/.test(name)) return new OdooError(Kind.AUTH, msg, name);
    if (/AccessError/.test(name)) return new OdooError(Kind.ACCESS, msg, name);
    if (/KeyError/.test(name) || /Object .* doesn't exist|model .* does not exist/i.test(msg))
        return new OdooError(Kind.MISSING_MODEL, msg, name);
    if (/AttributeError/.test(name) || /method .* does not exist|has no attribute|Private methods/i.test(msg))
        return new OdooError(Kind.MISSING_METHOD, msg, name);
    if (/TypeError/.test(name) || /unexpected keyword|positional argument/i.test(msg))
        return new OdooError(Kind.BAD_ARGS, msg, name);
    if (/ValueError/.test(name) && /Invalid field|Invalid groupby|aggregat/i.test(msg))
        return new OdooError(Kind.BAD_ARGS, msg, name);
    return new OdooError(Kind.SERVER, msg, name);
}

function mapJson2Error(res) {
    var j = res.json || {};
    var name = j.name || "";
    var msg = j.message || ("HTTP " + res.status);
    if (res.status === 401 || /AccessDenied|SessionExpired/.test(name)) return new OdooError(Kind.AUTH, msg, name);
    if (res.status === 403 || /AccessError/.test(name)) return new OdooError(Kind.ACCESS, msg, name);
    if (res.status === 404) {
        if (/model .* does not exist/i.test(msg)) return new OdooError(Kind.MISSING_MODEL, msg, name);
        return new OdooError(Kind.MISSING_METHOD, msg, name);
    }
    if (res.status === 422 || /TypeError/.test(name)) return new OdooError(Kind.BAD_ARGS, msg, name);
    if (/ValueError/.test(name) && /Invalid field|Invalid groupby|aggregat/i.test(msg))
        return new OdooError(Kind.BAD_ARGS, msg, name);
    return new OdooError(Kind.SERVER, msg, name);
}

// ───────────────────────────── Versions ─────────────────────────────

function parseVersion(info) {
    var vi = (info && info.server_version_info) || [];
    var first = String(vi[0] === undefined ? "" : vi[0]);
    var saas = first.indexOf("saas~") === 0;
    var major = parseInt(saas ? first.slice(5) : first, 10) || 0;
    var minor = parseInt(vi[1], 10) || 0;
    return {
        major: major,
        minor: minor,
        saas: saas,
        enterprise: vi[5] === "e" || /\+e/.test(info && info.server_version || ""),
        label: (info && info.server_version) || "?"
    };
}

function versionAtLeast(v, major, minor) {
    return v.major > major || (v.major === major && v.minor >= (minor || 0));
}

function cleanUrl(u) {
    u = String(u || "").trim();
    if (u && !/^https?:\/\//i.test(u)) u = "https://" + u;
    return u.replace(/\/+$/, "");
}

// KWallet entry name for one server/database/login (changing any of them means another key)
// KWallet entry name; the password (when signing in with one) is kept apart from the API key
function walletEntryFor(url, db, login, authMethod) {
    var host = cleanUrl(url).replace(/^https?:\/\//i, "");
    var entry = (login || "?").trim() + "@" + host + (db ? "/" + db : "");
    return authMethod === "password" ? entry + " (password)" : entry;
}

// Odoo API keys are 40 hexadecimal characters (secrets.token_hex(20))
function looksLikeApiKey(k) { return /^[0-9a-f]{40}$/i.test((k || "").trim()); }

// Typed with a non-Latin keyboard layout? (Arabic, Persian, Cyrillic … letters in a login or key)
function hasNonLatin(s) { return /[^\u0000-\u024f]/.test(s || ""); }

function fetchDatabases(url, timeoutMs) {
    return jsonRpc(cleanUrl(url) + "/web/database/list", {}, timeoutMs);
}

function fetchVersion(url, timeoutMs) {
    return jsonRpc(cleanUrl(url) + "/web/webclient/version_info", {}, timeoutMs).then(parseVersion);
}

// ───────────────────────────── Client ─────────────────────────────

function Client(opts) {
    this.url = cleanUrl(opts.url);
    this.db = (opts.db || "").trim();
    this.login = (opts.login || "").trim();
    this.authMethod = opts.authMethod === "password" ? "password" : "apikey";
    // keys never contain spaces: drop the ones a copy/paste brings along; passwords stay as typed
    this.key = this.authMethod === "apikey" ? (opts.apiKey || "").replace(/\s+/g, "") : (opts.apiKey || "");
    this.preferTransport = opts.transport || "auto"; // auto | json2 | jsonrpc
    this.preferCompany = opts.companyId || 0;
    this.timeout = opts.timeout || DEFAULT_TIMEOUT;
    this.log = opts.log || function () {};

    this.version = null;
    this.transport = null;
    this.uid = null;
    this.user = null;          // {id, name}
    this.company = null;       // {id, name, currency: {symbol, position, digits, name}}
    this.companies = [];       // [{id, name}]
    this.context = {};
    this.groupMethod = null;   // "formatted" | "legacy"
    this._access = {};
    this._fields = {};
    this._models = null;
    this.modules = null;
}

Client.prototype.connect = function () {
    var self = this;
    if (!self.url) return Promise.reject(new OdooError(Kind.CONFIG, "Server URL is missing"));
    if (!self.key) return Promise.reject(new OdooError(Kind.CONFIG,
        self.authMethod === "password" ? "Password is missing" : "API key is missing"));

    return fetchVersion(self.url, self.timeout).then(function (v) {
        self.version = v;
        self.groupMethod = (versionAtLeast(v, 19) || (v.saas && versionAtLeast(v, 18, 4))) ? "formatted" : "legacy";
        return self._resolveDb();
    }).then(function () {
        var t = self.preferTransport;
        // a password only works through the external RPC API (JSON-2 accepts API keys only)
        if (self.authMethod === "password") t = "jsonrpc";
        else if (t === "auto") t = versionAtLeast(self.version, 19) ? "json2" : "jsonrpc";
        return self._authenticate(t).catch(function (e) {
            // JSON-2 missing (route 404) or refused → fall back to JSON-RPC once
            if (t === "json2" && self.preferTransport === "auto" && e.kind !== Kind.NETWORK) {
                self.log("json2 failed (" + e + "), falling back to jsonrpc");
                return self._authenticate("jsonrpc");
            }
            throw e;
        });
    }).then(function () {
        return self._loadUserContext();
    }).then(function () {
        return self.describe();
    });
};

Client.prototype._resolveDb = function () {
    var self = this;
    if (self.db) return Promise.resolve();
    return jsonRpc(self.url + "/web/database/list", {}, self.timeout).then(function (dbs) {
        if (dbs && dbs.length === 1) self.db = dbs[0];
        else if (versionAtLeast(self.version, 19)) return; // JSON-2 can live without (dbfilter / single db)
        else throw new OdooError(Kind.CONFIG, "Database name is required", (dbs || []).join(", "));
    }, function () {
        if (!versionAtLeast(self.version, 19))
            throw new OdooError(Kind.CONFIG, "Database name is required (database list is disabled)");
    });
};

Client.prototype._authenticate = function (transport) {
    var self = this;
    self.transport = transport;
    if (transport === "jsonrpc") {
        if (!self.login) return Promise.reject(new OdooError(Kind.CONFIG, "Login is required"));
        return jsonRpc(self.url + "/jsonrpc", {
            service: "common", method: "authenticate", args: [self.db, self.login, self.key, {}]
        }, self.timeout).then(function (uid) {
            if (!uid) throw new OdooError(Kind.AUTH, self.authMethod === "password"
                ? "Invalid login or password (users with two-step verification must use an API key)"
                : "Invalid login or API key");
            self.uid = uid;
        }, function (e) {
            // the external RPC API can be switched off (module "rpc" uninstalled): only JSON-2 + key remain
            if (self.authMethod === "password" && e.kind !== Kind.NETWORK && e.kind !== Kind.TIMEOUT && e.kind !== Kind.AUTH)
                throw new OdooError(Kind.CONFIG, "This server does not accept passwords over its API; use an API key", String(e));
            throw e;
        });
    }
    // JSON-2: the bearer key identifies the user; find the uid through the login.
    return self.call("res.users", "context_get", {}).then(function () {
        if (!self.login) return null;
        return self.call("res.users", "search", { domain: [["login", "=", self.login]], limit: 1 });
    }).then(function (ids) {
        self.uid = ids && ids.length ? ids[0] : null;
    });
};

Client.prototype._loadUserContext = function () {
    var self = this;
    return self.call("res.users", "context_get", {}).then(function (ctx) {
        self.context = { lang: ctx.lang || "en_US", tz: ctx.tz || "UTC" };
        if (!self.uid) return null;
        return self.call("res.users", "read", { fields: ["name", "company_id", "company_ids"] }, [self.uid]);
    }).then(function (users) {
        var u = users && users[0];
        if (!u) return null;
        self.user = { id: u.id, name: u.name };
        var cid = u.company_id && u.company_id[0];
        var allowed = u.company_ids || [cid];
        if (self.preferCompany && allowed.indexOf(self.preferCompany) >= 0) cid = self.preferCompany;
        self.context.allowed_company_ids = [cid];
        return self.call("res.company", "read", { fields: ["name", "currency_id"] }, allowed);
    }).then(function (companies) {
        if (!companies) return null;
        self.companies = companies.map(function (c) { return { id: c.id, name: c.name }; });
        var active = companies.filter(function (c) {
            return c.id === self.context.allowed_company_ids[0];
        })[0] || companies[0];
        self.company = { id: active.id, name: active.name, currency: { name: active.currency_id[1] } };
        return self.call("res.currency", "read",
                         { fields: ["name", "symbol", "position", "decimal_places"] }, [active.currency_id[0]]);
    }).then(function (curs) {
        var c = curs && curs[0];
        if (c && self.company)
            self.company.currency = { name: c.name, symbol: c.symbol, position: c.position, digits: c.decimal_places };
    }).catch(function (e) {
        // A restricted user may not read companies/currencies: keep going with what we have.
        if (e.kind === Kind.AUTH || e.kind === Kind.NETWORK || e.kind === Kind.TIMEOUT) throw e;
        self.log("user context partially loaded: " + e);
    });
};

Client.prototype.describe = function () {
    return {
        url: this.url, db: this.db, version: this.version, transport: this.transport,
        uid: this.uid, user: this.user, company: this.company, companies: this.companies,
        context: this.context, groupMethod: this.groupMethod
    };
};

// Generic call. kwargs only (named arguments work on every transport); ids for record methods.
Client.prototype.call = function (model, method, kwargs, ids) {
    var self = this;
    var kw = {};
    for (var k in (kwargs || {})) kw[k] = kwargs[k];
    var ctx = {};
    for (var c in self.context) ctx[c] = self.context[c];
    for (var c2 in (kw.context || {})) ctx[c2] = kw.context[c2];
    kw.context = ctx;

    if (self.transport === "json2") {
        if (ids) kw.ids = ids;
        var headers = { "Authorization": "bearer " + self.key };
        if (self.db) headers["X-Odoo-Database"] = self.db;
        return httpPost(self.url + "/json/2/" + model + "/" + method, kw, headers, self.timeout).then(function (res) {
            if (res.status === 200) return res.json;
            throw mapJson2Error(res);
        });
    }
    return jsonRpc(self.url + "/jsonrpc", {
        service: "object", method: "execute_kw",
        args: [self.db, self.uid, self.key, model, method, ids ? [ids] : [], kw]
    }, self.timeout);
};

Client.prototype.count = function (model, domain) {
    return this.call(model, "search_count", { domain: domain || [] });
};

// ── Aggregation ──
// group(model, domain, ["date:day", "partner_id"], ["amount:sum"], {limit, order})
//   → [{ groups: {"date:day": {key, label, start}}, values: {"amount:sum": n}, count: n }]
Client.prototype.group = function (model, domain, groupby, aggregates, opts) {
    var self = this;
    opts = opts || {};
    var method = self.groupMethod || "legacy";
    return self._group(method, model, domain, groupby, aggregates, opts).catch(function (e) {
        if (e.kind !== Kind.MISSING_METHOD && e.kind !== Kind.BAD_ARGS) throw e;
        var other = method === "formatted" ? "legacy" : "formatted";
        self.log("group via " + method + " failed (" + e + "), trying " + other);
        return self._group(other, model, domain, groupby, aggregates, opts).then(function (rows) {
            self.groupMethod = other;
            return rows;
        });
    });
};

Client.prototype._group = function (method, model, domain, groupby, aggregates, opts) {
    if (method === "formatted") {
        var kw = { domain: domain || [], groupby: groupby || [], aggregates: (aggregates || []).concat(["__count"]) };
        if (opts.limit) kw.limit = opts.limit;
        if (opts.order) kw.order = opts.order;
        return this.call(model, "formatted_read_group", kw).then(function (rows) {
            return rows.map(function (r) {
                var out = { groups: {}, values: {}, count: r.__count || 0 };
                (groupby || []).forEach(function (g) { out.groups[g] = normGroupValue(g, r[g], null); });
                (aggregates || []).forEach(function (a) { out.values[a] = r[a] || 0; });
                return out;
            });
        });
    }
    // legacy read_group: aggregate key in the result is the field name
    var kw2 = { domain: domain || [], fields: (aggregates || []).slice(), groupby: groupby || [], lazy: false };
    if (opts.limit) kw2.limit = opts.limit;
    // "price_total:sum desc" → "price_total desc" (read_group orders by the aggregated field name)
    if (opts.order) kw2.orderby = opts.order.replace(/:(sum|avg|min|max|count_distinct|count)\b/g, "");
    return this.call(model, "read_group", kw2).then(function (rows) {
        return rows.map(function (r) {
            var out = { groups: {}, values: {}, count: r.__count || r[((groupby || [])[0] || "").split(":")[0] + "_count"] || 0 };
            (groupby || []).forEach(function (g) {
                var range = r.__range && r.__range[g];
                out.groups[g] = normGroupValue(g, r[g], range);
            });
            (aggregates || []).forEach(function (a) { out.values[a] = r[a.split(":")[0]] || 0; });
            return out;
        });
    });
};

function normGroupValue(spec, v, legacyRange) {
    var isTime = /:(hour|day|week|month|quarter|year)$/.test(spec);
    if (isTime) {
        var from = Array.isArray(v) ? v[0] : (legacyRange && legacyRange.from);
        var label = Array.isArray(v) ? v[1] : v;
        return { key: from || null, label: label || "", start: from ? parseUtc(from) : null };
    }
    if (Array.isArray(v)) return { key: v[0], label: v[1] };
    return { key: v, label: v === false ? "" : String(v) };
}

function parseUtc(s) {
    var m = /^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2})(?::(\d{2}))?)?/.exec(s || "");
    if (!m) return null;
    if (m[4] === undefined) return new Date(+m[1], +m[2] - 1, +m[3]);
    return new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0)));
}

// Sum an aggregate over all groups (handy for "total over a range" on every version)
function sumOf(rows, agg) {
    var t = 0;
    for (var i = 0; i < rows.length; i++) t += (agg ? rows[i].values[agg] : rows[i].count) || 0;
    return t;
}

// ── Capability probing ──

// Which of these models exist? Returns {model: true|false} or null when ir.model is not readable.
Client.prototype.probeModels = function (models) {
    var self = this;
    return self.call("ir.model", "search_read", {
        domain: [["model", "in", models]], fields: ["model"]
    }).then(function (rows) {
        var found = {};
        rows.forEach(function (r) { found[r.model] = true; });
        var res = {};
        models.forEach(function (m) { res[m] = !!found[m]; });
        self._models = res;
        return res;
    }, function () { return null; });
};

// Which of these apps are installed? Sets and returns {name: true|false}, or null when
// ir.module.module is not readable for this user (then models and access decide alone).
Client.prototype.probeModules = function (names) {
    var self = this;
    return self.call("ir.module.module", "search_read", {
        domain: [["name", "in", names], ["state", "=", "installed"]], fields: ["name"]
    }).then(function (rows) {
        var found = {};
        rows.forEach(function (r) { found[r.name] = true; });
        var res = {};
        names.forEach(function (n) { res[n] = !!found[n]; });
        self.modules = res;
        return res;
    }, function () { self.modules = null; return null; });
};

// → "ok" | "missing" | "denied" | "error"
Client.prototype.canRead = function (model) {
    var self = this;
    if (self._access[model]) return Promise.resolve(self._access[model]);
    if (self._models && self._models[model] === false) return Promise.resolve(self._access[model] = "missing");

    var attempts = [];
    if (versionAtLeast(self.version, 18)) attempts.push(function () {
        // record method: pass an empty id list so execute_kw does not need positional ids
        return self.call(model, "has_access", { operation: "read" }, []);
    });
    attempts.push(function () {
        return self.call(model, "check_access_rights", { operation: "read", raise_exception: false });
    });
    attempts.push(function () {
        return self.call(model, "search", { domain: [], limit: 1 }).then(function () { return true; });
    });

    function run(i) {
        if (i >= attempts.length) return Promise.resolve("error");
        return attempts[i]().then(function (ok) { return ok ? "ok" : "denied"; }, function (e) {
            if (e.kind === Kind.MISSING_MODEL) return "missing";
            if (e.kind === Kind.ACCESS) return "denied";
            if (e.kind === Kind.AUTH || e.kind === Kind.NETWORK || e.kind === Kind.TIMEOUT) throw e;
            return run(i + 1);
        });
    }
    return run(0).then(function (r) { self._access[model] = r; return r; });
};

Client.prototype.fields = function (model) {
    var self = this;
    if (self._fields[model]) return Promise.resolve(self._fields[model]);
    return self.call(model, "fields_get", { attributes: ["type", "store"] }).then(function (f) {
        self._fields[model] = f;
        return f;
    });
};

// ── Deep links ──

Client.prototype.modernUrls = function () {
    return this.version ? versionAtLeast(this.version, 17, 2) : true;
};

Client.prototype.actionUrl = function (xmlid, resId) {
    if (this.modernUrls())
        return this.url + "/odoo/action-" + xmlid + (resId ? "/" + resId : "");
    var cids = this.company ? "&cids=" + this.company.id : "";
    return this.url + "/web#action=" + xmlid + (resId ? "&id=" + resId + "&view_type=form" : "") + cids;
};

Client.prototype.recordUrl = function (model, id) {
    if (this.modernUrls()) return this.url + "/odoo/" + model + "/" + id;
    return this.url + "/web#id=" + id + "&model=" + model + "&view_type=form";
};
