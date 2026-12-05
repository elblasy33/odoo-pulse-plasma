import QtQuick
import org.kde.plasma.plasmoid
import org.kde.notification

import "../code/odoo.js" as Odoo
import "../code/cards.js" as Cards
import "../code/period.js" as Period
import "../code/cache.js" as Cache
import "../code/format.js" as Fmt

// The dashboard's brain: connection, capability probing, refresh cycle, offline cache, KPIs and alerts.
// Views only read its properties and call refresh()/setPeriod()/open().
Item {
    id: dash
    visible: false

    readonly property var cfg: Plasmoid.configuration
    readonly property bool demo: cfg.demoMode
    readonly property bool configured: demo || (cfg.serverUrl.trim() !== "" && cfg.login.trim() !== "")
    readonly property bool privacy: cfg.privacyMode
    readonly property bool compactNumbers: cfg.compactNumbers

    // idle | unconfigured | nokey | connecting | ready | offline | error
    property string status: "idle"
    property string errorText: ""
    property string errorKind: ""
    property var info: null
    property var client: null
    property var cards: ({})                 // id → {state, vm, ts, cached, error}
    property double lastUpdate: 0
    property bool busy: false
    property int alertCount: 0
    property var alerts: []
    property var periodInfo: Period.compute(cfg.period, new Date(), firstDayOfWeek())

    // Layout: every card has a place in `layout.order`; the user hides some; the server rules out others.
    readonly property var layout: Cards.resolveLayout(cfg.preset, cfg.cardOrder, cfg.hiddenCards)
    readonly property var allIds: Cards.allIds()
    readonly property var cardIds: Cards.wanted(layout)                       // what the user asked for
    readonly property var visibleIds: cardIds.filter(id => available(id))    // … and the server can provide
    // available on this server but hidden by the user (offered in "Add card")
    readonly property var addableIds: layout.order.filter(id => layout.hidden.indexOf(id) >= 0 && available(id))
    readonly property var sections: Cards.sections(visibleIds, cfg.groupOrder, cfg.cardGroups)
    readonly property bool grouped: cfg.groupMode !== "flat"
    readonly property bool paged: cfg.groupMode === "pages" && sections.length > 0
    // current page (pages mode): the remembered one if it still has cards, otherwise the first
    readonly property int pageIndex: {
        const i = sections.findIndex(s => s.group === cfg.currentPage);
        return i >= 0 ? i : 0;
    }
    readonly property var pageIds: sections.length ? sections[Math.min(pageIndex, sections.length - 1)].ids : []
    function setPage(i) {
        if (!sections.length) return;
        const n = sections.length;
        cfg.currentPage = sections[((i % n) + n) % n].group;
    }

    // full screen presentation: the cards of every page, page after page
    property bool presenting: false
    property string presentStart: ""
    readonly property var slideIds: sections.reduce((a, s) => a.concat(s.ids), [])
    function present(fromId) { presentStart = fromId || (paged ? (pageIds[0] || "") : ""); presenting = true; }
    property bool editMode: false
    readonly property var currency: info && info.company ? info.company.currency
                                    : (demo ? { symbol: "$", position: "before", digits: 2 } : null)
    readonly property string companyName: demo ? i18n("Demo company") : (info && info.company ? info.company.name : "")
    readonly property string versionLabel: demo ? "demo" : (info && info.version ? info.version.label : "")
    readonly property string serverUrl: client ? client.url : Odoo.cleanUrl(cfg.serverUrl)
    // web client home: /odoo since 17.2, /web before
    readonly property string homeUrl: {
        const v = info && info.version;
        const modern = !v || v.major > 17 || (v.major === 17 && v.minor >= 2);
        return serverUrl ? serverUrl + (modern ? "/odoo" : "/web") : "";
    }

    property int _generation: 0
    property int _retryDelay: 30
    property string _apiKey: ""
    property string _startedSignature: ""

    signal notify(string title, string text, string url)

    function firstDayOfWeek() { return Qt.locale().firstDayOfWeek % 7; }
    function profileKey() {
        return demo ? "demo" : [Odoo.cleanUrl(cfg.serverUrl), cfg.database, cfg.login, cfg.companyId].join("|");
    }
    function cacheKey(id) { return profileKey() + "|" + id + "|" + cfg.period; }

    function _setCard(id, patch) {
        const next = Object.assign({}, cards);
        next[id] = Object.assign({}, cards[id] || {}, patch);
        cards = next;
    }

    // ── formatting helpers for views ──
    function money(v) { return privacy ? "•••••" : Fmt.money(v, currency, compactNumbers, Qt.locale()); }
    function moneyFull(v) { return privacy ? "•••••" : Fmt.money(v, currency, false, Qt.locale()); }
    function integer(v) { return privacy ? "••" : Fmt.integer(v, Qt.locale()); }
    function percent(r) { return Fmt.percent(r, Qt.locale()); }
    function open(url) { if (url) Qt.openUrlExternally(url); }

    function updatedText() {
        if (!lastUpdate) return "";
        const r = Fmt.relativeTime(lastUpdate, Date.now());
        if (r.unit === "now") return i18n("Updated just now");
        if (r.unit === "min") return i18np("Updated %1 minute ago", "Updated %1 minutes ago", r.n);
        if (r.unit === "hour") return i18np("Updated %1 hour ago", "Updated %1 hours ago", r.n);
        return i18np("Updated %1 day ago", "Updated %1 days ago", r.n);
    }

    // ── lifecycle ──
    function start() {
        _generation++;
        _startedSignature = connectionSignature;
        client = null;
        info = null;
        cards = ({});
        errorText = "";
        lastUpdate = 0;
        if (!configured) { status = "unconfigured"; return; }
        _loadCached();
        if (demo) { status = "ready"; _publishAvailability(); refresh(); return; }
        status = "connecting";
        const gen = _generation;
        _obtainKey(key => {
            if (gen !== _generation) return;   // settings changed meanwhile: a newer start() owns the state
            if (!key) { status = "nokey"; return; }
            _apiKey = key;
            _connect();
        });
    }

    function _obtainKey(cb) {
        if (cfg.secretStore === "config") { cb(cfg.apiKeyPlain); return; }
        secrets.read(Odoo.walletEntryFor(cfg.serverUrl, cfg.database, cfg.login, cfg.authMethod), (secret, found) => cb(found ? secret : ""));
    }

    function _connect() {
        const gen = _generation;
        status = "connecting";
        const c = new Odoo.Client({
            url: cfg.serverUrl, db: cfg.database, login: cfg.login, apiKey: _apiKey, authMethod: cfg.authMethod,
            transport: cfg.transport, companyId: cfg.companyId,
            log: m => console.log("OdooPulse:", m)
        });
        c.connect().then(desc => {
            if (gen !== _generation) return null;
            client = c;
            info = desc;
            Cache.put(profileKey() + "|info", desc);
            return Promise.all([c.probeModules(Cards.allModules()), c.probeModels(Cards.allModels())])
                .then(() => _probeCards(gen));
        }).then(() => {
            if (gen !== _generation || !client) return;
            status = "ready";
            _retryDelay = 30;
            console.info("OdooPulse: connected to Odoo", versionLabelOf(c), "via", c.transport, "· cards:",
                         cardIds.map(id => id + "=" + ((cards[id] || {}).state || "?")).join(" "));
            refresh();
        }).catch(e => {
            if (gen !== _generation) return;
            _fail(e);
        });
    }

    function versionLabelOf(c) { return c.version ? c.version.label : "?"; }

    function _probeCards(gen) {
        return Promise.all(allIds.map(id => {
            const card = Cards.byId(id);
            return Cards.probe(client, card).then(state => {
                if (gen !== _generation) return;
                if (state !== "ok") _setCard(id, { state: "hidden", reason: state });
                else if (!cards[id] || cards[id].state === "hidden") _setCard(id, { state: "pending" });
            });
        })).then(() => { if (gen === _generation) _publishAvailability(); });
    }

    // A card the server cannot provide (app not installed, no access) has state "hidden".
    function available(id) { return !cards[id] || cards[id].state !== "hidden"; }
    function unavailableReason(id) { return cards[id] && cards[id].state === "hidden" ? cards[id].reason || "" : ""; }

    // Settings pages cannot see this object: leave them "id=ok|nomodule|denied|…" in the configuration.
    function _publishAvailability() {
        const list = allIds.map(id => id + "=" + (available(id) ? "ok"
                         : (unavailableReason(id) === "missing" ? "nomodule" : unavailableReason(id) || "error")));
        if (list.join(",") !== Cards.list(cfg.cardStatus).join(",")) cfg.cardStatus = list;
    }

    // ── layout editing (from the widget itself; settings write the same keys) ──
    function _saveLayout(order, hidden) {
        cfg.cardOrder = order;
        cfg.hiddenCards = hidden;
        if (cfg.preset !== "auto") cfg.preset = "auto";
    }
    function hideCard(id) {
        if (layout.hidden.indexOf(id) < 0) _saveLayout(layout.order, layout.hidden.concat([id]));
    }
    function showCard(id) {
        _saveLayout(layout.order, layout.hidden.filter(x => x !== id));
    }
    function moveCard(id, beforeId) {
        if (id === beforeId) return;
        _saveLayout(Cards.moveBefore(layout.order, id, beforeId), layout.hidden);
    }
    // drop onto another card: take its place (after it when moving forward, before it when moving back)
    function dropCard(id, targetId) {
        const o = layout.order;
        const from = o.indexOf(id), to = o.indexOf(targetId);
        if (from < 0 || to < 0 || from === to) return;
        if (from > to) { moveCard(id, targetId); return; }
        const rest = o.filter(x => x !== id);
        rest.splice(rest.indexOf(targetId) + 1, 0, id);
        _saveLayout(rest, layout.hidden);
    }
    function moveStep(id, delta) {
        // neighbours = visible cards of the same section when grouped
        const g = cardGroup(id);
        const peers = grouped ? visibleIds.filter(x => cardGroup(x) === g) : visibleIds;
        _saveLayout(Cards.moveStep(layout.order, peers, id, delta), layout.hidden);
    }
    function canMove(id, delta) {
        const g = cardGroup(id);
        const peers = grouped ? visibleIds.filter(x => cardGroup(x) === g) : visibleIds;
        const i = peers.indexOf(id);
        return i >= 0 && i + delta >= 0 && i + delta < peers.length;
    }
    function sizeOf(id) { return Cards.sizeOf(id, cfg.cardSizes); }
    function spanFor(id) { return Cards.spanFor(id, cfg.cardSizes); }
    function setCardSize(id, size) { cfg.cardSizes = Cards.withSize(cfg.cardSizes, id, size); }
    function isCollapsed(group) { return Cards.list(cfg.collapsedGroups).indexOf(group) >= 0; }
    function toggleGroup(group) {
        const l = Cards.list(cfg.collapsedGroups);
        cfg.collapsedGroups = isCollapsed(group) ? l.filter(g => g !== group) : l.concat([group]);
    }
    function moveGroup(group, delta) {
        const o = Cards.groupOrder(cfg.groupOrder);
        const i = o.indexOf(group), j = i + delta;
        if (i < 0 || j < 0 || j >= o.length) return;
        o[i] = o[j]; o[j] = group;
        cfg.groupOrder = o;
    }
    function groupTitle(g) {
        switch (g) {
        case "sales": return i18n("Sales");
        case "finance": return i18n("Finance");
        case "operations": return i18n("Operations");
        case "productivity": return i18n("My work");
        }
        return g;
    }
    function groupIcon(g) {
        switch (g) {
        case "sales": return "office-chart-line";
        case "finance": return "view-currency-list";
        case "operations": return "package";
        case "productivity": return "view-task";
        }
        return "folder";
    }
    function cardGroup(id) { return Cards.groupOf(id, cfg.cardGroups); }
    // move a card to another section / page (and follow it there in pages mode)
    function setCardGroup(id, group) {
        cfg.cardGroups = Cards.withGroup(cfg.cardGroups, id, group);
        if (paged) cfg.currentPage = group;
    }
    readonly property var groupIds: Cards.GROUPS
    function cardTitle(id) {
        switch (id) {
        case "sales": return i18n("Sales");
        case "receivables": return i18n("Receivables vs Payables");
        case "activities": return i18n("My activities");
        case "crm": return i18n("CRM pipeline");
        case "stock": return i18n("Inventory");
        case "pos": return i18n("Point of Sale");
        case "pnl": return i18n("Revenue vs Expenses");
        case "aging": return i18n("Receivables aging");
        case "top": return i18n("Top customers & products");
        }
        return id;
    }

    function _fail(e) {
        const kind = e && e.kind ? e.kind : "server";
        errorText = (e && e.message) ? e.message : String(e);
        errorKind = kind;
        console.warn("OdooPulse:", kind, errorText);
        if (kind === Odoo.Kind.NETWORK || kind === Odoo.Kind.TIMEOUT) {
            status = "offline";
            retryTimer.interval = _retryDelay * 1000;
            retryTimer.restart();
            _retryDelay = Math.min(_retryDelay * 2, 600);
        } else {
            status = "error";
        }
    }

    function _loadCached() {
        const meta = Cache.get(profileKey() + "|info");
        if (meta && !demo) info = meta.value;
        let newest = 0;
        cardIds.forEach(id => {
            const hit = Cache.get(cacheKey(id));
            if (hit) {
                _setCard(id, { state: "ok", vm: hit.value, ts: hit.ts, cached: true });
                newest = Math.max(newest, hit.ts);
            }
        });
        lastUpdate = newest;
        _computeDerived(false);
    }

    function setPeriod(kind) {
        if (cfg.period === kind) return;
        cfg.period = kind;     // persists; triggers onPeriodChanged below
    }

    function refreshIfStale() {
        if (Date.now() - lastUpdate > 60 * 1000) refresh();
    }

    function refresh() {
        if (!configured) { status = "unconfigured"; return; }
        if (!demo && !client) {
            if (status !== "connecting" && _apiKey) _connect();
            else if (status !== "connecting") start();
            return;
        }
        const gen = ++_generation;
        periodInfo = Period.compute(cfg.period, new Date(), firstDayOfWeek());
        const p = periodInfo;
        busy = true;
        const jobs = cardIds.map(id => {
            const card = Cards.byId(id);
            if (cards[id] && cards[id].state === "hidden") return Promise.resolve();
            _setCard(id, { loading: true });
            const work = demo
                ? new Promise(resolve => resolve(card.demo(p)))
                : card.fetch(client, p);
            return work.then(vm => {
                if (gen !== _generation) return;
                _setCard(id, { state: "ok", vm: vm, ts: Date.now(), cached: false, loading: false, error: "" });
                Cache.put(cacheKey(id), vm);
            }, e => {
                if (gen !== _generation) return;
                const kind = e && e.kind;
                if (kind === Odoo.Kind.ACCESS || kind === Odoo.Kind.MISSING_MODEL) {
                    _setCard(id, { state: "hidden", reason: kind, loading: false });
                } else {
                    _setCard(id, { loading: false, error: (e && e.message) || String(e),
                                   state: cards[id] && cards[id].vm ? "ok" : "error" });
                    if (kind === Odoo.Kind.NETWORK || kind === Odoo.Kind.TIMEOUT) throw e;
                    if (kind === Odoo.Kind.AUTH) throw e;
                }
            });
        });
        Promise.all(jobs).then(() => {
            if (gen !== _generation) return;
            busy = false;
            lastUpdate = Date.now();
            if (status === "offline") status = "ready";
            console.info("OdooPulse: refreshed", cfg.period, "·",
                         cardIds.map(id => id + "=" + ((cards[id] || {}).state || "?")).join(" "));
            _computeDerived(true);
        }, e => {
            if (gen !== _generation) return;
            busy = false;
            _computeDerived(false);
            if (e && e.kind === Odoo.Kind.AUTH) { client = null; _fail(e); }
            else _fail(e);
        });
    }

    // ── KPIs & alerts ──
    function kpi(kpiId) {
        const cardId = kpiId.split(".")[0];
        const st = cards[cardId];
        if (!st || !st.vm) return null;
        const k = Cards.byId(cardId).kpis(st.vm)[kpiId];
        return k || null;
    }

    function kpiLabel(kpiId) {
        switch (kpiId) {
        case "sales.total": return i18n("Sales");
        case "sales.toInvoice": return i18n("Orders to invoice");
        case "receivables.overdue": return i18n("Overdue receivables");
        case "receivables.net": return i18n("Net position");
        case "activities.overdue": return i18n("Overdue activities");
        case "crm.pipeline": return i18n("Pipeline");
        case "crm.weighted": return i18n("Weighted pipeline");
        case "stock.late": return i18n("Late transfers");
        case "stock.ready": return i18n("Transfers ready");
        case "pos.total": return i18n("Point of Sale");
        case "pnl.profit": return i18n("Profit");
        case "aging.over90": return i18n("Receivables over 90 days");
        }
        return kpiId;
    }

    function kpiText(kpiId) {
        const k = kpi(kpiId);
        if (!k) return "—";
        return k.kind === "money" ? money(k.value) : integer(k.value);
    }

    function alertText(a) {
        switch (a.id) {
        case "activities.overdue": return i18np("%1 overdue activity", "%1 overdue activities", a.count);
        case "receivables.lateInvoices": return i18np("%1 overdue customer invoice", "%1 overdue customer invoices", a.count);
        case "stock.late": return i18np("%1 late transfer", "%1 late transfers", a.count);
        case "stock.reorder": return i18np("%1 product to reorder", "%1 products to reorder", a.count);
        }
        return a.id + ": " + a.count;
    }

    function _computeDerived(fresh) {
        const list = [];
        cardIds.forEach(id => {
            const st = cards[id];
            if (!st || !st.vm || st.state === "hidden") return;
            Cards.byId(id).alerts(st.vm).forEach(a => {
                a.card = id;
                const links = st.vm.links || {};
                a.url = (a.link && links[a.link]) || links.main || links.receivable || "";
                list.push(a);
            });
        });
        alerts = list;
        alertCount = list.reduce((s, a) => s + a.count, 0);
        if (fresh && !demo) _notifyChanges(list);
    }

    // Notify only when a count grows compared to the last fresh reading (never on first run)
    function _notifyChanges(list) {
        const key = profileKey() + "|alerts";
        const prev = Cache.get(key);
        const now = {};
        list.forEach(a => now[a.id] = a.count);
        Cache.put(key, now);
        if (!prev || !cfg.notifications) return;
        list.forEach(a => {
            const before = prev.value[a.id] || 0;
            if (a.count > before) notify(i18n("Odoo Pulse"), alertText(a), a.url);
        });
    }

    // ── wiring ──
    Secrets { id: secrets }

    Notification {
        id: notification
        componentName: "plasma_workspace"
        eventId: "notification"
        iconName: "office-chart-area-stacked"
        autoDelete: false
        property string url: ""
        defaultAction: NotificationAction {
            label: i18n("Open in Odoo")
            onActivated: dash.open(notification.url)
        }
    }
    onNotify: (title, text, url) => {
        notification.title = title;
        notification.text = text;
        notification.url = url;
        notification.sendEvent();
    }

    // Reconnect (debounced) when connection settings change
    readonly property string connectionSignature: [cfg.serverUrl, cfg.database, cfg.login, cfg.transport, cfg.authMethod,
        cfg.companyId, cfg.secretStore, cfg.apiKeyPlain, cfg.demoMode].join("\u0001")
    // (the configuration is loaded after creation: ignore the initial change that matches start())
    onConnectionSignatureChanged: if (connectionSignature !== _startedSignature) restartTimer.restart()
    // only a change of the wanted *set* needs data (reordering, resizing and collapsing do not)
    readonly property string wantedSet: cardIds.slice().sort().join(",")
    onWantedSetChanged: if (status === "ready") refresh()

    Connections {
        target: Plasmoid.configuration
        function onPeriodChanged() { dash._loadCachedPeriod(); dash.refresh(); }
    }
    function _loadCachedPeriod() {
        periodInfo = Period.compute(cfg.period, new Date(), firstDayOfWeek());
        cardIds.forEach(id => {
            if (cards[id] && cards[id].state === "hidden") return;
            const hit = Cache.get(cacheKey(id));
            _setCard(id, hit ? { state: "ok", vm: hit.value, ts: hit.ts, cached: true }
                             : { state: "pending", vm: null });
        });
    }

    // debounced; settings that flip during loading and settle on the same values do not reconnect
    Timer { id: restartTimer; interval: 800; onTriggered: if (dash.connectionSignature !== dash._startedSignature) dash.start() }
    // never stay "connecting" forever (wallet prompt left open, server hanging…)
    Timer {
        interval: 60000
        running: dash.status === "connecting"
        onTriggered: { dash._generation++; dash._fail(new Odoo.OdooError(Odoo.Kind.TIMEOUT, i18n("Connection timed out"))); }
    }
    Timer { id: retryTimer; repeat: false; onTriggered: dash.refresh() }
    Timer {
        id: refreshTimer
        interval: Math.max(1, dash.cfg.refreshMinutes) * 60 * 1000
        running: dash.status === "ready"
        repeat: true
        onTriggered: dash.refresh()
    }
    // keeps "Updated n minutes ago" fresh
    property int tick: 0
    Timer { interval: 30000; running: true; repeat: true; onTriggered: dash.tick++ }

    Component.onCompleted: start()
}
