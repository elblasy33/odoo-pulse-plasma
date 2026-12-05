// Live test against a real Odoo: connects, probes every card and fetches it for each period.
//   ODOO_URL=http://localhost:8019 ODOO_DB=mydb ODOO_LOGIN=me@example.com ODOO_API_KEY=... node tests/live.mjs
// Without credentials it only checks the unauthenticated version endpoint.
import { loadLibs } from "./harness.mjs";

const { Period, Odoo, Cards } = loadLibs();
const env = process.env;
const url = env.ODOO_URL || "http://localhost:8069";

const v = await Odoo.fetchVersion(url);
console.log(`server ${url}: Odoo ${v.label} (major ${v.major}.${v.minor}${v.enterprise ? ", enterprise" : ""})`);
if (!env.ODOO_API_KEY) { console.log("no ODOO_API_KEY: skipping authenticated checks"); process.exit(0); }

const client = new Odoo.Client({
    url, db: env.ODOO_DB, login: env.ODOO_LOGIN, apiKey: env.ODOO_API_KEY,
    transport: env.ODOO_TRANSPORT || "auto", log: (m) => console.log("   log:", m),
});
const info = await client.connect();
console.log(`connected via ${info.transport}, uid=${info.uid}, user=${info.user && info.user.name}, ` +
    `company=${info.company && info.company.name} [${info.company && info.company.currency.symbol}], group=${info.groupMethod}, tz=${info.context.tz}`);

console.log("installed apps:", await client.probeModules(Cards.allModules()) ?? "(not readable for this user — models decide)");
await client.probeModels(Cards.allModels());
let failed = 0;
for (const card of Cards.CARDS) {
    const state = await Cards.probe(client, card);
    if (state !== "ok") { console.log(`- ${card.id}: hidden (${state})`); continue; }
    for (const kind of ["today", "week", "month"]) {
        const p = Period.compute(kind, new Date(), 1);
        const t0 = Date.now();
        try {
            const vm = await card.fetch(client, p);
            const kpis = card.kpis(vm);
            const brief = Object.entries(kpis).map(([k, x]) => `${k}=${Math.round(x.value)}${x.delta != null && x.delta !== undefined ? ` (${(x.delta * 100).toFixed(1)}%)` : ""}`).join(" ");
            console.log(`- ${card.id}/${kind}: ok ${Date.now() - t0}ms  ${brief}`);
        } catch (e) {
            failed++;
            console.log(`- ${card.id}/${kind}: FAILED ${e}`);
        }
    }
}
console.log(`links: ${client.actionUrl("sale.action_orders")}`);
process.exit(failed ? 1 : 0);
