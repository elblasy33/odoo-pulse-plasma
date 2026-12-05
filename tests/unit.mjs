// Offline unit tests: periods, version parsing, URL building, card demo data.
// Run: node tests/unit.mjs
import assert from "node:assert/strict";
import { loadLibs } from "./harness.mjs";

const { Period, Odoo, Cards } = loadLibs();
let n = 0;
const same = (a, b) => assert.equal(JSON.stringify(a), JSON.stringify(b)); // arrays from another vm realm
const t = async (name, fn) => { await fn(); n++; console.log("  ✓", name); };

console.log("period.js");
await t("today compares with yesterday at the same time", () => {
    const now = new Date(2026, 11, 5, 14, 30);
    const p = Period.compute("today", now, 1);
    assert.equal(p.start.getTime(), new Date(2026, 11, 5).getTime());
    assert.equal(p.prevStart.getTime(), new Date(2026, 11, 4).getTime());
    assert.equal(p.prevEnd.getTime(), new Date(2026, 11, 4, 14, 30).getTime());
    assert.equal(p.buckets.length, 24);
    assert.equal(p.buckets.filter((b) => !b.future).length, 15); // 00..14
});
await t("week starts on the locale first day (Saturday)", () => {
    const now = new Date(2026, 11, 5, 9); // Saturday
    const p = Period.compute("week", now, 6);
    assert.equal(p.start.getTime(), new Date(2026, 11, 5).getTime());
    const q = Period.compute("week", now, 1); // Monday
    assert.equal(q.start.getTime(), new Date(2026, 10, 30).getTime());
    assert.equal(q.prevStart.getTime(), new Date(2026, 10, 23).getTime());
});
await t("month to-date clamps to previous month length", () => {
    const now = new Date(2026, 2, 31, 12); // 31 March
    const p = Period.compute("month", now, 1);
    assert.equal(p.prevStart.getTime(), new Date(2026, 1, 1).getTime());
    assert.ok(p.prevEnd.getTime() <= new Date(2026, 2, 1).getTime()); // never beyond end of February
    assert.equal(p.buckets.length, 31);
});
await t("fillBuckets places hour groups and nulls the future", () => {
    const now = new Date(2026, 11, 5, 10, 5);
    const p = Period.compute("today", now, 1);
    const s = Period.fillBuckets(p, [{ start: new Date(2026, 11, 5, 9), value: 50 }, { start: new Date(2026, 11, 5, 9), value: 25 }]);
    assert.equal(s[9], 75); assert.equal(s[3], 0); assert.equal(s[11], null);
});
await t("growth handles zero base", () => {
    assert.equal(Period.growth(150, 100), 0.5);
    assert.equal(Period.growth(0, 0), 0);
    assert.equal(Period.growth(10, 0), null);
});
await t("datetime domains are UTC, date domains are local", () => {
    const d = new Date(Date.UTC(2026, 11, 5, 22, 0, 0));
    assert.equal(Period.toOdooDatetime(d), "2026-12-05 22:00:00");
    assert.equal(Period.toOdooDate(new Date(2026, 0, 9)), "2026-01-09");
});

console.log("odoo.js");
await t("parses community / enterprise / saas versions", () => {
    let v = Odoo.parseVersion({ server_version: "19.0+e-20260324", server_version_info: [19, 0, 0, "final", 0, "e"] });
    assert.equal(v.major, 19); assert.equal(v.enterprise, true); assert.equal(v.saas, false);
    v = Odoo.parseVersion({ server_version: "saas~18.4+e", server_version_info: ["saas~18", 4, 0, "final", 0, "e"] });
    assert.equal(v.major, 18); assert.equal(v.minor, 4); assert.equal(v.saas, true);
    v = Odoo.parseVersion({ server_version: "16.0", server_version_info: [16, 0, 0, "final", 0, ""] });
    assert.equal(v.major, 16); assert.equal(v.enterprise, false);
});
await t("deep links follow the version's router", () => {
    const c = new Odoo.Client({ url: "erp.example.com/", apiKey: "x" });
    assert.equal(c.url, "https://erp.example.com");
    c.version = { major: 18, minor: 0 };
    assert.equal(c.actionUrl("sale.action_orders"), "https://erp.example.com/odoo/action-sale.action_orders");
    assert.equal(c.recordUrl("sale.order", 7), "https://erp.example.com/odoo/sale.order/7");
    c.version = { major: 16, minor: 0 }; c.company = { id: 3 };
    assert.equal(c.actionUrl("sale.action_orders"), "https://erp.example.com/web#action=sale.action_orders&cids=3");
});
await t("legacy and formatted group rows normalize identically", () => {
    const a = Odoo.normGroupValue("date:day", ["2026-12-05", "05 Dec 2026"], null);
    const b = Odoo.normGroupValue("date:day", "05 Dec 2026", { from: "2026-12-05", to: "2026-12-06" });
    assert.equal(a.start.getTime(), b.start.getTime());
    const m = Odoo.normGroupValue("partner_id", [4, "Azure"], null);
    assert.equal(m.key, 4); assert.equal(m.label, "Azure");
});

await t("sign-in input checks: key shape, keyboard layout, pasted line breaks", () => {
    const k = "0123456789abcdef0123456789abcdef01234567";
    assert.ok(Odoo.looksLikeApiKey(k) && !Odoo.looksLikeApiKey("ش" + k.slice(1)) && !Odoo.looksLikeApiKey("secret"));
    assert.ok(Odoo.hasNonLatin("aش") && !Odoo.hasNonLatin("josé@example.com"));
    same(new Odoo.Client({ url: "http://x", apiKey: "\n" + k + "\n\n" }).key, k);                         // key: cleaned
    same(new Odoo.Client({ url: "http://x", apiKey: " p w ", authMethod: "password" }).key, " p w ");     // password: as typed
    same(Odoo.walletEntryFor("https://h/", "db", "me", "password"), "me@h/db (password)");
});

console.log("cards.js");
await t("every card has a complete contract and valid demo data", () => {
    const p = Period.compute("week", new Date(), 1);
    for (const c of Cards.CARDS) {
        for (const k of ["id", "group", "module", "view", "models", "span", "fetch", "kpis", "alerts", "demo"]) assert.ok(c[k], `${c.id}.${k}`);
        const vm = c.demo(p);
        const kpis = c.kpis(vm);
        for (const id of Object.keys(kpis)) assert.ok(Cards.KPI_IDS.includes(id), `unknown KPI ${id}`);
        assert.ok(Array.isArray(c.alerts(vm)));
        assert.ok(Cards.GROUPS.includes(c.group), `${c.id}.group`);
    }
});
await t("presets resolve to known cards", () => {
    same(Cards.resolveOrder("finance"), ["receivables", "pnl", "aging", "sales", "activities"]);
    same(Cards.resolveOrder("custom", ["activities", "bogus"]), ["activities"]);
    same(Cards.resolveOrder("custom", []), Cards.PRESETS.executive);
});

await t("layout: auto shows every card in the user's order, new cards appended, hidden ones out", () => {
    const l = Cards.resolveLayout("auto", ["pnl", "bogus", "sales"], ["crm", "bogus"]);
    same(l.order.slice(0, 2), ["pnl", "sales"]);
    same(l.order.length, Cards.CARDS.length);
    same(l.hidden, ["crm"]);
    assert.ok(!Cards.wanted(l).includes("crm"));
    // a QStringList arrives as an array-like; a comma string too
    same(Cards.resolveLayout("", "aging,stock", "").order.slice(0, 2), ["aging", "stock"]);
});
await t("layout: named template = its cards, the rest hidden; legacy custom list", () => {
    const l = Cards.resolveLayout("operations", [], []);
    same(Cards.wanted(l), Cards.PRESETS.operations);
    same(Cards.wanted(Cards.resolveLayout("custom", ["activities", "sales"], [])), ["activities", "sales"]);
    same(Cards.wanted(Cards.presetLayout("finance")), Cards.PRESETS.finance);
});
await t("layout: moving cards", () => {
    const o = ["sales", "crm", "pos", "pnl"];
    same(Cards.moveBefore(o, "pos", "sales"), ["pos", "sales", "crm", "pnl"]);
    same(Cards.moveStep(o, ["sales", "pos"], "pos", -1), ["pos", "sales", "crm", "pnl"]);   // crm hidden: skipped
    same(Cards.moveStep(o, ["sales", "pos"], "sales", 1), ["crm", "pos", "sales", "pnl"]);
    same(Cards.moveStep(o, ["sales", "pos"], "pos", 1), o);
});
await t("layout: sizes and sections", () => {
    same(Cards.sizeOf("sales", []), "2x1");
    const s = Cards.withSize([], "sales", "2x2");
    same(s, ["sales=2x2"]);
    same(Cards.spanFor("sales", s), { w: 2, h: 2, minW: 1 });
    same(Cards.withSize(s, "sales", "2x1"), []);            // back to default: entry removed
    const sec = Cards.sections(["activities", "pnl", "sales", "crm"], ["finance"]);
    same(sec.map(x => x.group), ["finance", "sales", "productivity"]);
    same(sec[1].ids, ["sales", "crm"]);
});
await t("pages: a card moved to another section follows the override", () => {
    const o = Cards.withGroup([], "activities", "sales");
    same(o, ["activities=sales"]);
    same(Cards.groupOf("activities", o), "sales");
    same(Cards.withGroup(o, "activities", "productivity"), []);   // back home: entry removed
    const sec = Cards.sections(["sales", "activities", "pnl"], [], o);
    same(sec.map(x => [x.group, x.ids]), [["sales", ["sales", "activities"]], ["finance", ["pnl"]]]);
});
await t("probe: a card whose app is not installed is ruled out before any model call", async () => {
    const client = { modules: { crm: false }, canRead: () => { throw new Error("must not be called"); } };
    same(await Cards.probe(client, Cards.byId("crm")), "nomodule");
});

console.log(`\n${n} tests passed`);
