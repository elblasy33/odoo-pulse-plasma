.pragma library
.import "period.js" as Period
.import "odoo.js" as Odoo

// ─────────────────────────────────────────────────────────────────────────────
// Card registry. One entry = one card. To add a card:
//   1. add an object to CARDS (data side: probe requirements, fetch, kpis, alerts, demo)
//   2. add its view in contents/ui/cards/<View>.qml (receives `vm`, `period`, `fmt`)
// The data side never touches the UI and the UI never touches the network.
//
//   id        unique key, also used in configuration (enabled/ordered card list)
//   group     logical section: sales | finance | operations | productivity (see GROUPS)
//   module    Odoo app that provides it; when the app is not installed the card is not offered
//   models    models that must exist AND be readable, otherwise the card hides itself quietly
//   needsUid  card needs the current user id (e.g. "my" activities)
//   span      preferred Bento size {w, h} in grid cells; minW lets the grid shrink it on narrow widgets
//   fetch(client, period) → Promise<vm>    (server-side aggregation only)
//   kpis(vm)  → { kpiId: {value, kind: "money"|"int", delta?: ratio|null, alert?: bool} } for the panel
//   alerts(vm)→ [{id, level: "warning"|"error", count}]  used by the panel dot and notifications
//   demo(period) → vm with plausible fake numbers (Demo mode / screenshots / development)
// ─────────────────────────────────────────────────────────────────────────────

function today(period) { return Period.toOdooDate(period.today); }

function concat() {
    var out = [];
    for (var i = 0; i < arguments.length; i++) out = out.concat(arguments[i]);
    return out;
}

// Small deterministic RNG for demo data
function rng(seed) {
    var s = seed % 2147483647; if (s <= 0) s += 2147483646;
    return function () { s = s * 16807 % 2147483647; return (s - 1) / 2147483646; };
}

// ── mail.activity ───────────────────────────────────────────────────────────
var activities = {
    id: "activities",
    group: "productivity",
    module: "mail",
    view: "ActivitiesCard.qml",
    models: ["mail.activity"],
    needsUid: true,
    span: { w: 1, h: 1 },
    fetch: function (client, period) {
        var mine = [["user_id", "=", client.uid]];
        var t = today(period);
        return Promise.all([
            client.count("mail.activity", concat(mine, [["date_deadline", "<", t]])),
            client.count("mail.activity", concat(mine, [["date_deadline", "=", t]])),
            client.count("mail.activity", concat(mine, [["date_deadline", ">", t]])),
            client.group("mail.activity", concat(mine, [["date_deadline", "<=", t]]),
                         ["res_model_id"], [])
                .catch(function () { return []; })
        ]).then(function (r) {
            var byModel = r[3].filter(function (g) { return g.groups.res_model_id.label; }).map(function (g) {
                return { label: g.groups.res_model_id.label, count: g.count };
            }).sort(function (a, b) { return b.count - a.count; }).slice(0, 4);
            return {
                overdue: r[0], today: r[1], planned: r[2], total: r[0] + r[1] + r[2],
                byModel: byModel,
                links: { main: client.actionUrl("mail.mail_activity_action") }
            };
        });
    },
    kpis: function (vm) {
        return { "activities.overdue": { value: vm.overdue, kind: "int", alert: vm.overdue > 0 } };
    },
    alerts: function (vm) {
        return vm.overdue > 0 ? [{ id: "activities.overdue", level: "warning", count: vm.overdue }] : [];
    },
    demo: function () {
        return {
            overdue: 3, today: 5, planned: 12, total: 20,
            byModel: [{ label: "Sales Order", count: 4 }, { label: "Lead/Opportunity", count: 3 },
                      { label: "Contact", count: 1 }],
            links: {}
        };
    }
};

// ── sale ────────────────────────────────────────────────────────────────────
var CONFIRMED = [["state", "not in", ["draft", "sent", "cancel"]]];

var sales = {
    id: "sales",
    group: "sales",
    module: "sale",
    view: "SalesCard.qml",
    models: ["sale.report", "sale.order"],
    span: { w: 2, h: 1, minW: 1 },
    fetch: function (client, period) {
        var gran = "date:" + period.granularity;
        return Promise.all([
            client.group("sale.report",
                         concat(CONFIRMED, Period.rangeDomain("date", period.start, period.end)),
                         [gran], ["price_total:sum"]),
            client.group("sale.report",
                         concat(CONFIRMED, Period.rangeDomain("date", period.prevStart, period.prevEnd)),
                         ["company_id"], ["price_total:sum"]),
            client.count("sale.order", [["state", "in", ["draft", "sent"]]]),
            client.count("sale.order", [["invoice_status", "=", "to invoice"]])
        ]).then(function (r) {
            var series = Period.fillBuckets(period, r[0].map(function (g) {
                return { start: g.groups[gran].start, value: g.values["price_total:sum"] };
            }));
            var total = Odoo.sumOf(r[0], "price_total:sum");
            var previous = Odoo.sumOf(r[1], "price_total:sum");
            var newer = client.version && client.version.major >= 20;
            return {
                total: total,
                previous: previous,
                growth: Period.growth(total, previous),
                // sale.report has one row per order line, so count lines ≠ orders: keep it out of the UI
                series: series,
                quotations: r[2],
                toInvoice: r[3],
                links: {
                    main: client.actionUrl("sale.action_orders"),
                    quotations: client.actionUrl("sale.action_quotations_with_onboarding"),
                    toInvoice: client.actionUrl(newer ? "sale.action_orders" : "sale.action_orders_to_invoice")
                }
            };
        });
    },
    kpis: function (vm) {
        return {
            "sales.total": { value: vm.total, kind: "money", delta: vm.growth },
            "sales.toInvoice": { value: vm.toInvoice, kind: "int" }
        };
    },
    alerts: function () { return []; },
    demo: function (period) {
        var rand = rng(period.kind.length * 97 + period.buckets.length);
        var shape = period.granularity === "hour"
            ? function (i) { return (i >= 8 && i <= 20) ? Math.sin((i - 8) / 12 * Math.PI) : 0.02; }
            : function () { return 0.6 + 0.4 * rand(); };
        var scale = period.granularity === "hour" ? 9000 : 42000;
        var series = period.buckets.map(function (b, i) {
            return b.future ? null : Math.round(scale * shape(i) * (0.7 + 0.6 * rand()));
        });
        var total = series.reduce(function (a, v) { return a + (v || 0); }, 0);
        var previous = Math.round(total / (1 + (rand() * 0.4 - 0.1)));
        return {
            total: total, previous: previous, growth: Period.growth(total, previous), series: series,
            quotations: 14, toInvoice: 6, links: {}
        };
    }
};

// ── account ─────────────────────────────────────────────────────────────────
var receivables = {
    id: "receivables",
    group: "finance",
    module: "account",
    view: "ReceivablesCard.qml",
    models: ["account.move.line", "account.move"],
    span: { w: 2, h: 1, minW: 1 },
    fetch: function (client, period) {
        var t = today(period);
        // account_type (16+) vs account_internal_type (≤15)
        var modern = !client.version || client.version.major >= 16;
        var typeField = modern ? "account_type" : "account_internal_type";
        var R = modern ? "asset_receivable" : "receivable";
        var P = modern ? "liability_payable" : "payable";
        var open = [["parent_state", "=", "posted"], ["reconciled", "=", false]];
        var overdue = [["date_maturity", "<", t]];
        function sum(domain) {
            return client.group("account.move.line", domain, ["company_id"], ["amount_residual:sum"])
                .then(function (rows) { return Odoo.sumOf(rows, "amount_residual:sum"); });
        }
        var lateInvoices = [["move_type", "=", "out_invoice"], ["state", "=", "posted"],
                            ["payment_state", "in", ["not_paid", "partial"]], ["invoice_date_due", "<", t]];
        var lateBills = [["move_type", "=", "in_invoice"], ["state", "=", "posted"],
                         ["payment_state", "in", ["not_paid", "partial"]], ["invoice_date_due", "<", t]];
        return Promise.all([
            sum(concat(open, [[typeField, "=", R]])),
            sum(concat(open, [[typeField, "=", R]], overdue)),
            sum(concat(open, [[typeField, "=", P]])),
            sum(concat(open, [[typeField, "=", P]], overdue)),
            client.count("account.move", lateInvoices),
            client.count("account.move", lateBills)
        ]).then(function (r) {
            return {
                receivable: r[0], receivableOverdue: r[1],
                payable: Math.abs(r[2]), payableOverdue: Math.abs(r[3]),
                net: r[0] + r[2],
                lateInvoices: r[4], lateBills: r[5],
                links: {
                    receivable: client.actionUrl("account.action_move_out_invoice_type"),
                    payable: client.actionUrl("account.action_move_in_invoice_type")
                }
            };
        });
    },
    kpis: function (vm) {
        return {
            "receivables.overdue": { value: vm.receivableOverdue, kind: "money", alert: vm.lateInvoices > 0 },
            "receivables.net": { value: vm.net, kind: "money" }
        };
    },
    alerts: function (vm) {
        return vm.lateInvoices > 0 ? [{ id: "receivables.lateInvoices", level: "warning", count: vm.lateInvoices }] : [];
    },
    demo: function () {
        return {
            receivable: 186400, receivableOverdue: 52300, payable: 97250, payableOverdue: 12800,
            net: 89150, lateInvoices: 7, lateBills: 2, links: {}
        };
    }
};

// ── crm ─────────────────────────────────────────────────────────────────────
var crm = {
    id: "crm",
    group: "sales",
    module: "crm",
    view: "CrmCard.qml",
    models: ["crm.lead"],
    span: { w: 2, h: 1, minW: 1 },
    fetch: function (client, period) {
        var open = [["type", "=", "opportunity"], ["stage_id.is_won", "=", false]];
        var won = [["type", "=", "opportunity"], ["stage_id.is_won", "=", true]];
        return Promise.all([
            client.group("crm.lead", open, ["stage_id"], ["expected_revenue:sum", "prorated_revenue:sum"]),
            client.group("crm.lead", concat(won, Period.rangeDomain("date_closed", period.start, period.end)),
                         ["company_id"], ["expected_revenue:sum"])
        ]).then(function (r) {
            var stages = r[0].filter(function (g) { return g.groups.stage_id.key; }).map(function (g) {
                return { label: g.groups.stage_id.label, count: g.count,
                         amount: g.values["expected_revenue:sum"], weighted: g.values["prorated_revenue:sum"] };
            });
            return {
                stages: stages,
                total: Odoo.sumOf(r[0], "expected_revenue:sum"),
                weighted: Odoo.sumOf(r[0], "prorated_revenue:sum"),
                count: Odoo.sumOf(r[0]),
                wonCount: Odoo.sumOf(r[1]),
                wonAmount: Odoo.sumOf(r[1], "expected_revenue:sum"),
                links: { main: client.actionUrl("crm.crm_lead_action_pipeline") }
            };
        });
    },
    kpis: function (vm) {
        return {
            "crm.pipeline": { value: vm.total, kind: "money" },
            "crm.weighted": { value: vm.weighted, kind: "money" }
        };
    },
    alerts: function () { return []; },
    demo: function () {
        var stages = [
            { label: "New", count: 12, amount: 96000, weighted: 9600 },
            { label: "Qualified", count: 8, amount: 74000, weighted: 22200 },
            { label: "Proposition", count: 5, amount: 52000, weighted: 36400 },
            { label: "Negotiation", count: 3, amount: 31000, weighted: 27900 }
        ];
        return {
            stages: stages, total: 253000, weighted: 96100, count: 28, wonCount: 4, wonAmount: 41500, links: {}
        };
    }
};

// ── stock ───────────────────────────────────────────────────────────────────
var ACTIVE_PICKING = ["assigned", "waiting", "confirmed"];

var stock = {
    id: "stock",
    group: "operations",
    module: "stock",
    view: "StockCard.qml",
    models: ["stock.picking"],
    span: { w: 1, h: 1 },
    fetch: function (client) {
        var nowUtc = Period.toOdooDatetime(new Date());
        return Promise.all([
            client.count("stock.picking", [["picking_type_code", "=", "incoming"], ["state", "=", "assigned"]]),
            client.count("stock.picking", [["picking_type_code", "=", "outgoing"], ["state", "=", "assigned"]]),
            client.count("stock.picking", [["state", "in", ["waiting", "confirmed"]]]),
            client.count("stock.picking", [["state", "in", ACTIVE_PICKING], ["scheduled_date", "<", nowUtc]]),
            // replenishment needs extra rights: unknown (null) rather than failing the whole card
            client.count("stock.warehouse.orderpoint", [["qty_to_order", ">", 0]]).catch(function () { return null; })
        ]).then(function (r) {
            return {
                receipts: r[0], deliveries: r[1], waiting: r[2], late: r[3], reorder: r[4],
                links: {
                    main: client.actionUrl("stock.action_picking_tree_ready"),
                    late: client.actionUrl("stock.action_picking_tree_late"),
                    waiting: client.actionUrl("stock.action_picking_tree_all"),
                    reorder: client.actionUrl("stock.action_orderpoint")
                }
            };
        });
    },
    kpis: function (vm) {
        return {
            "stock.late": { value: vm.late, kind: "int", alert: vm.late > 0 },
            "stock.ready": { value: vm.receipts + vm.deliveries, kind: "int" }
        };
    },
    alerts: function (vm) {
        var out = [];
        if (vm.late > 0) out.push({ id: "stock.late", level: "warning", count: vm.late, link: "late" });
        if (vm.reorder > 0) out.push({ id: "stock.reorder", level: "warning", count: vm.reorder, link: "reorder" });
        return out;
    },
    demo: function () {
        return { receipts: 6, deliveries: 11, waiting: 4, late: 3, reorder: 5, links: {} };
    }
};

// ── point_of_sale ───────────────────────────────────────────────────────────
var POS_DONE = [["state", "not in", ["draft", "cancel"]]];

var pos = {
    id: "pos",
    group: "sales",
    module: "point_of_sale",
    view: "PosCard.qml",
    models: ["pos.order", "pos.session"],
    span: { w: 2, h: 1, minW: 1 },
    fetch: function (client, period) {
        var gran = "date_order:" + period.granularity;
        return Promise.all([
            client.group("pos.order", concat(POS_DONE, Period.rangeDomain("date_order", period.start, period.end)),
                         [gran], ["amount_total:sum"]),
            client.group("pos.order", concat(POS_DONE, Period.rangeDomain("date_order", period.prevStart, period.prevEnd)),
                         ["company_id"], ["amount_total:sum"]),
            client.count("pos.session", [["state", "in", ["opening_control", "opened", "closing_control"]]])
        ]).then(function (r) {
            var total = Odoo.sumOf(r[0], "amount_total:sum");
            var orders = Odoo.sumOf(r[0]);
            var previous = Odoo.sumOf(r[1], "amount_total:sum");
            return {
                total: total, previous: previous, growth: Period.growth(total, previous),
                orders: orders, average: orders ? total / orders : 0,
                series: Period.fillBuckets(period, r[0].map(function (g) {
                    return { start: g.groups[gran].start, value: g.values["amount_total:sum"] };
                })),
                openSessions: r[2],
                links: {
                    main: client.actionUrl("point_of_sale.action_pos_pos_form"),
                    sessions: client.actionUrl("point_of_sale.action_pos_session")
                }
            };
        });
    },
    kpis: function (vm) {
        return { "pos.total": { value: vm.total, kind: "money", delta: vm.growth } };
    },
    alerts: function () { return []; },
    demo: function (period) {
        var rand = rng(period.buckets.length * 31 + 7);
        var series = period.buckets.map(function (b, i) {
            if (b.future) return null;
            if (period.granularity === "hour") return (i >= 9 && i <= 22) ? Math.round(600 + 1400 * rand()) : 0;
            return Math.round(9000 + 6000 * rand());
        });
        var total = series.reduce(function (a, v) { return a + (v || 0); }, 0);
        var previous = Math.round(total * (0.85 + 0.3 * rand()));
        var orders = Math.round(total / 38);
        return {
            total: total, previous: previous, growth: Period.growth(total, previous), orders: orders,
            average: orders ? total / orders : 0, series: series, openSessions: 2, links: {}
        };
    }
};

// ── account: revenue vs expenses (to-date) ──────────────────────────────────
var INCOME_TYPES = ["income", "income_other"];
var EXPENSE_TYPES = ["expense", "expense_depreciation", "expense_direct_cost"];

var pnl = {
    id: "pnl",
    group: "finance",
    module: "account",
    view: "PnlCard.qml",
    models: ["account.move.line"],
    span: { w: 1, h: 1 },
    fetch: function (client, period) {
        var modern = !client.version || client.version.major >= 16;
        var incomeDom = modern ? [["account_id.account_type", "in", INCOME_TYPES]]
                               : [["account_id.internal_group", "=", "income"]];
        var expenseDom = modern ? [["account_id.account_type", "in", EXPENSE_TYPES]]
                                : [["account_id.internal_group", "=", "expense"]];
        var posted = [["parent_state", "=", "posted"]];
        function balance(dom, from, to) {
            return client.group("account.move.line", concat(posted, dom, Period.rangeDomain("date", from, to, true)),
                                ["company_id"], ["balance:sum"])
                .then(function (rows) { return Odoo.sumOf(rows, "balance:sum"); });
        }
        return Promise.all([
            balance(incomeDom, period.start, period.end),
            balance(expenseDom, period.start, period.end),
            balance(incomeDom, period.prevStart, period.prevEnd),
            balance(expenseDom, period.prevStart, period.prevEnd)
        ]).then(function (r) {
            var revenue = -r[0], expenses = r[1];
            var profit = revenue - expenses;
            var prevProfit = -r[2] - r[3];
            return {
                revenue: revenue, expenses: expenses, profit: profit,
                margin: revenue ? profit / revenue : null,
                previousProfit: prevProfit, growth: Period.growth(profit, prevProfit),
                links: { main: client.actionUrl("account.action_account_moves_all") }
            };
        });
    },
    kpis: function (vm) {
        return { "pnl.profit": { value: vm.profit, kind: "money", delta: vm.growth } };
    },
    alerts: function () { return []; },
    demo: function () {
        return { revenue: 128400, expenses: 91700, profit: 36700, margin: 0.286, previousProfit: 31200,
                 growth: Period.growth(36700, 31200), links: {} };
    }
};

// ── account: receivables aging ──────────────────────────────────────────────
var aging = {
    id: "aging",
    group: "finance",
    module: "account",
    view: "AgingCard.qml",
    models: ["account.move.line"],
    span: { w: 1, h: 1 },
    fetch: function (client, period) {
        var modern = !client.version || client.version.major >= 16;
        var recv = modern ? [["account_type", "=", "asset_receivable"]] : [["account_internal_type", "=", "receivable"]];
        var open = concat([["parent_state", "=", "posted"], ["reconciled", "=", false]], recv);
        var t = period.today;
        function day(n) { return Period.toOdooDate(Period.addDays(t, -n)); }
        var buckets = [
            [["date_maturity", ">=", day(0)]],                                        // not due
            [["date_maturity", "<", day(0)], ["date_maturity", ">=", day(30)]],       // 1–30
            [["date_maturity", "<", day(30)], ["date_maturity", ">=", day(60)]],      // 31–60
            [["date_maturity", "<", day(60)], ["date_maturity", ">=", day(90)]],      // 61–90
            [["date_maturity", "<", day(90)]]                                         // 90+
        ];
        return Promise.all(buckets.map(function (b) {
            return client.group("account.move.line", concat(open, b), ["company_id"], ["amount_residual:sum"])
                .then(function (rows) { return Odoo.sumOf(rows, "amount_residual:sum"); });
        })).then(function (v) {
            return {
                buckets: v, total: v.reduce(function (a, x) { return a + x; }, 0),
                overdue: v[1] + v[2] + v[3] + v[4],
                links: { main: client.actionUrl("account.action_move_out_invoice_type") }
            };
        });
    },
    kpis: function (vm) { return { "aging.over90": { value: vm.buckets[4], kind: "money", alert: vm.buckets[4] > 0 } }; },
    alerts: function () { return []; },
    demo: function () {
        var b = [134100, 28600, 12400, 6200, 5100];
        return { buckets: b, total: 186400, overdue: 52300, links: {} };
    }
};

// ── sale.report: best customers and products over the period ───────────────
var top = {
    id: "top",
    group: "sales",
    module: "sale",
    view: "TopCard.qml",
    models: ["sale.report"],
    span: { w: 1, h: 1 },
    fetch: function (client, period) {
        var domain = concat(CONFIRMED, Period.rangeDomain("date", period.start, period.end));
        var opts = { limit: 5, order: "price_total:sum desc" };
        function rows(field, model) {
            return client.group("sale.report", concat(domain, [[field, "!=", false]]), [field], ["price_total:sum"], opts)
                .then(function (rs) {
                    return rs.map(function (r) {
                        var g = r.groups[field];
                        return { id: g.key, label: g.label, amount: r.values["price_total:sum"],
                                 url: g.key ? client.recordUrl(model, g.key) : "" };
                    }).sort(function (a, b) { return b.amount - a.amount; }).slice(0, 5);
                });
        }
        return Promise.all([rows("partner_id", "res.partner"), rows("product_id", "product.product")]).then(function (r) {
            return { customers: r[0], products: r[1], links: { main: client.actionUrl("sale.action_orders") } };
        });
    },
    kpis: function () { return {}; },
    alerts: function () { return []; },
    demo: function (period) {
        var f = period.kind === "today" ? 1 : period.kind === "week" ? 5 : 21;
        function mk(names) {
            return names.map(function (n, i) { return { id: i + 1, label: n, amount: Math.round(f * 4200 / (i + 1.3)), url: "" }; });
        }
        return {
            customers: mk(["Deco Addict", "Azure Interior", "Gemini Furniture", "Ready Mat", "Lumber Inc"]),
            products: mk(["Office Chair", "Large Desk", "Drawer Black", "Cabinet with Doors", "Desk Combination"]),
            links: {}
        };
    }
};

var CARDS = [sales, receivables, activities, crm, stock, pos, pnl, aging, top];

// Logical sections, in their default order. Titles live in the UI (translated there).
var GROUPS = ["sales", "finance", "operations", "productivity"];

// Templates. "auto" = every card whose app is installed, in the user's order, minus the ones they hid.
var PRESETS = {
    executive: ["sales", "pnl", "receivables", "crm", "top", "activities"],
    sales: ["sales", "top", "crm", "pos", "activities"],
    finance: ["receivables", "pnl", "aging", "sales", "activities"],
    operations: ["stock", "pos", "sales", "activities"]
};

// Selectable sizes (grid cells, columns × rows)
var SIZES = ["1x1", "2x1", "1x2", "2x2"];

// KPIs selectable for the panel (compact) view
var KPI_IDS = ["sales.total", "sales.toInvoice", "receivables.overdue", "receivables.net", "activities.overdue",
               "crm.pipeline", "crm.weighted", "stock.late", "stock.ready", "pos.total", "pnl.profit", "aging.over90"];

function byId(id) {
    for (var i = 0; i < CARDS.length; i++) if (CARDS[i].id === id) return CARDS[i];
    return null;
}

function allIds() { return CARDS.map(function (c) { return c.id; }); }

function list(v) {
    if (!v) return [];
    if (typeof v === "string") return v.split(",").map(function (x) { return x.trim(); }).filter(Boolean);
    var out = [];
    for (var i = 0; i < v.length; i++) out.push(String(v[i]));   // QStringList / JS array
    return out;
}

// Every known id exactly once: the user's order first, cards they never ordered (new ones) after,
// in registry order.
function normalizeOrder(order) {
    var out = [];
    list(order).forEach(function (id) { if (byId(id) && out.indexOf(id) < 0) out.push(id); });
    CARDS.forEach(function (c) { if (out.indexOf(c.id) < 0) out.push(c.id); });
    return out;
}

// Effective layout from the configuration → {order: [all ids], hidden: [ids the user does not want]}
//   preset "auto" (or empty): cardOrder + hiddenCards
//   preset "custom" (settings of 0.1): cardOrder lists the shown cards, everything else hidden
//   named preset: its cards in its order, everything else hidden
function resolveLayout(preset, cardOrder, hiddenCards) {
    var ids, order;
    if (preset && preset !== "auto" && preset !== "custom" && PRESETS[preset]) ids = PRESETS[preset];
    else if (preset === "custom") ids = list(cardOrder).filter(byId);
    if (ids) {
        order = normalizeOrder(ids);
        return { order: order, hidden: order.filter(function (id) { return ids.indexOf(id) < 0; }) };
    }
    order = normalizeOrder(cardOrder);
    var hidden = list(hiddenCards).filter(function (id) { return !!byId(id); });
    return { order: order, hidden: hidden };
}

// Ordered ids the user wants to see (availability on the server is checked separately)
function wanted(layout) {
    return layout.order.filter(function (id) { return layout.hidden.indexOf(id) < 0; });
}

// Old API (kept for tests / settings written by 0.1)
function resolveOrder(preset, customList) {
    var l = resolveLayout(preset || "executive", customList, []);
    var w = wanted(l);
    return w.length ? w : PRESETS.executive.slice();
}

// Layout produced by applying a template: its cards shown in its order, the rest hidden but kept
function presetLayout(name) {
    var ids = PRESETS[name] || allIds();
    var order = normalizeOrder(ids);
    return { order: order, hidden: order.filter(function (id) { return ids.indexOf(id) < 0; }) };
}

// "id=2x1" entries → span {w, h, minW}
function parseSizes(sizes) {
    var out = {};
    list(sizes).forEach(function (e) {
        var m = /^([a-z_]+)=(\d)x(\d)$/.exec(e);
        if (m) out[m[1]] = { w: +m[2], h: +m[3] };
    });
    return out;
}
function sizeOf(id, sizes) {
    var o = parseSizes(sizes)[id];
    var card = byId(id);
    var s = o || (card ? card.span : { w: 1, h: 1 });
    return s.w + "x" + (s.h || 1);
}
function spanFor(id, sizes) {
    var o = parseSizes(sizes)[id];
    var card = byId(id);
    var base = card ? card.span : { w: 1, h: 1 };
    return o ? { w: o.w, h: o.h, minW: 1 } : base;
}
function withSize(sizes, id, size) {
    var card = byId(id);
    var def = card ? card.span.w + "x" + (card.span.h || 1) : "1x1";
    var out = list(sizes).filter(function (e) { return e.split("=")[0] !== id; });
    if (size && size !== def) out.push(id + "=" + size);
    return out;
}

// Group order: the user's, then any missing group
function groupOrder(order) {
    var out = list(order).filter(function (g) { return GROUPS.indexOf(g) >= 0; });
    GROUPS.forEach(function (g) { if (out.indexOf(g) < 0) out.push(g); });
    return out;
}

// Section (page) of a card: the user's choice ("id=group" entries) or the card's own
function groupOf(id, overrides) {
    var l = list(overrides);
    for (var i = 0; i < l.length; i++) {
        var p = l[i].split("=");
        if (p[0] === id && GROUPS.indexOf(p[1]) >= 0) return p[1];
    }
    var c = byId(id);
    return c ? c.group : "";
}
function withGroup(overrides, id, group) {
    var out = list(overrides).filter(function (e) { return e.split("=")[0] !== id; });
    var c = byId(id);
    if (c && group && group !== c.group) out.push(id + "=" + group);
    return out;
}

// [{group, ids}] for the given ordered ids, empty groups left out
function sections(ids, order, overrides) {
    return groupOrder(order).map(function (g) {
        return { group: g, ids: ids.filter(function (id) { return groupOf(id, overrides) === g; }) };
    }).filter(function (s) { return s.ids.length > 0; });
}

// Move `id` before `beforeId` (or to the end of its group when beforeId is empty) in a full order
function moveBefore(order, id, beforeId) {
    var out = order.filter(function (x) { return x !== id; });
    var i = beforeId ? out.indexOf(beforeId) : -1;
    if (i < 0) {
        // end of the order
        var last = out.length - 1;
        i = last + 1;
    }
    out.splice(i, 0, id);
    return out;
}

// Move by one step among `visible` ids (only those count as neighbours), within the full order
function moveStep(order, visible, id, delta) {
    var v = visible.indexOf(id);
    var target = visible[v + delta];
    if (v < 0 || !target) return order;
    if (delta < 0) return moveBefore(order, id, target);
    var out = order.filter(function (x) { return x !== id; });
    var at = out.indexOf(target) + 1;
    out.splice(at, 0, id);
    return out;
}

// Is the card usable for this client? → Promise<"ok"|"nomodule"|"missing"|"denied"|"nouser"|"error">
function probe(client, card) {
    if (client.modules && card.module && client.modules[card.module] === false) return Promise.resolve("nomodule");
    if (card.needsUid && !client.uid) return Promise.resolve("nouser");
    return Promise.all(card.models.map(function (m) { return client.canRead(m); })).then(function (rs) {
        for (var i = 0; i < rs.length; i++) if (rs[i] !== "ok") return rs[i];
        return "ok";
    });
}

function allModels() {
    var seen = {}, out = [];
    CARDS.forEach(function (c) { c.models.forEach(function (m) { if (!seen[m]) { seen[m] = 1; out.push(m); } }); });
    return out;
}

function allModules() {
    var out = [];
    CARDS.forEach(function (c) { if (c.module && out.indexOf(c.module) < 0) out.push(c.module); });
    return out;
}
