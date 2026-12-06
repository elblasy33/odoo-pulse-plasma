<img src="package/contents/icons/odoo-pulse.svg" width="96" align="right" alt="Odoo Pulse icon">

# Odoo Pulse — KDE Plasma 6 widget for Odoo

Live business KPIs from any standard Odoo server (14 → 20) on your KDE Plasma 6 desktop or panel,
drawn natively with Kirigami and QuickCharts. No WebView, no Python/C++ build step: QML + JavaScript only.

![Odoo Pulse on the desktop and in the panel, connected to Odoo 19 and Odoo 20](docs/screenshot.png)

*Two widgets on the same desktop: Odoo 19 (left, Sales page) and Odoo 20 (right, Finance page), plus the panel
indicator (top bar) showing today's sales.*

## Features

- **Any standard Odoo**, Community or Enterprise, 14 → 20: version detection, JSON-2 on 19+ and JSON-RPC below,
  `formatted_read_group` or `read_group`, `/odoo/` or `/web#` deep links — all automatic.
- **Shows what you have**: cards appear only for the Odoo apps that are installed and that the user may read.
  No admin rights needed.
- **Pages and sections**: Sales, Finance, Operations, My work — tabs, collapsible sections or one grid.
- **Arrange it your way**: drag and drop, four card sizes, hide / add cards, move a card to another page.
- **Full screen** wall-screen mode that flips through the cards or shows a whole page.
- **Panel indicator**: one KPI with its growth and a red dot when something is overdue.
- **Today / Week / Month**, compared like-for-like with the same span before.
- **Secure sign-in**: API key or password, kept in KWallet.
- **Offline cache**, automatic refresh, desktop notifications when overdue items increase, privacy mode.
- **Multi-company** (currency of the selected company), light / dark themes, **Arabic and English** with
  right-to-left layout.

## Requirements

- KDE Plasma 6 (`kpackagetool6`), Qt 6
- `gettext` (`msgfmt`) to compile the translations at install time
- Optional: KWallet with `kwallet-query` and `kdialog` (to store the key or password safely)
- Optional: Node.js 18+ to run the tests

| Section | Card | Odoo app | Shows |
|---|---|---|---|
| Sales | Sales | `sale` | sparkline over the period, growth vs the same span before, quotations, orders to invoice |
| Sales | Top customers & products | `sale` | the 5 best customers / products of the period, each opens its record |
| Finance | Revenue vs Expenses | `account` | posted income/expense over the period, profit, margin, growth |
| Finance | Receivables vs Payables | `account` | open amounts, overdue part, late customer invoices / vendor bills |
| Finance | Receivables aging | `account` | not due, 1–30, 31–60, 61–90, 90+ days |
| Sales | CRM pipeline | `crm` | open opportunities by stage (expected revenue), weighted total, won in the period |
| Operations | Inventory | `stock` | receipts/deliveries ready, waiting, late transfers, products to reorder |
| Sales | Point of Sale | `point_of_sale` | sales per hour/day, growth, orders and average ticket, open sessions |
| My work | My activities | `mail` | overdue / today / planned donut |

By default the widget shows **every card whose Odoo app is installed**, one **page per section**
(Sales, Finance, Operations, My work) with tabs on top (the mouse wheel over the tabs flips pages). Settings → *Cards*
can show all sections one under the other, or a single grid. Any card can be moved to another page.

Installed apps are read from `ir.module.module` when the user may
(administrators); for everyone else a model that does not exist means its app is not installed, and the access
probe rules out what the user may not read.

Arranging, directly on the widget:

- **⋯ on a card** (hover): move earlier / later, move to another page, size (small, wide, tall, large), full screen, hide.
- **Arrange cards** (header): drag cards to a new place, move sections up / down, bring hidden cards back.
- **+** (header): add a hidden card again.
- Settings → *Cards*: the same, as a list per section with the server status of each card
  (available / app not installed / no access), templates (Executive, Sales manager, Finance, Operations),
  grouped or single-grid display.

**Full screen** (header button, right-click menu, or ⋯ → *Show full screen* on a card): a wall-screen view that
flips through the cards automatically (every 20 s by default, Settings → *General*) or shows a whole page at once.
Keys: ← → flip, Space pause, G whole page / one card, F5 refresh, Esc leave.

In a panel the widget shows one chosen KPI with its growth and a red dot when something is overdue.

## Install

**From the KDE Store:** *Add Widgets → Get New Widgets → Download New Plasma Widgets*, search “Odoo Pulse”.
Or download `odoo-pulse-<version>.plasmoid` from the [releases](https://github.com/elblasy33/odoo-pulse-plasma/releases)
and run `kpackagetool6 -t Plasma/Applet -i odoo-pulse-<version>.plasmoid`
(`-u` to upgrade, then `systemctl --user restart plasma-plasmashell`).

**From source:**

```sh
git clone https://github.com/elblasy33/odoo-pulse-plasma.git
cd odoo-pulse-plasma
tools/install.sh          # compiles translations, installs/upgrades with kpackagetool6
tools/install.sh --remove
```

Then *Add Widgets → Odoo Pulse*. Upgrading a widget that is already on the desktop needs
`systemctl --user restart plasma-plasmashell`.

Development without installing: `tools/dev.sh` (desktop), `tools/dev.sh panel`, `tools/dev.sh ar` (right-to-left).
Translations are only loaded from an installed package, so `dev.sh ar` shows the mirrored layout with English text.

## Connect

1. In Odoo: avatar → *Preferences / My Profile* → *Account Security* → *New API Key*.
   A dedicated read-only user is a good idea; the widget never writes.
2. Widget settings → *Connection*: server URL, database (*Detect* lists them when the server allows it), login.
3. *Set API key…* opens a password dialog and stores the key in **KWallet**
   (folder `OdooPulse`, one entry per `login@host/db`). The key never appears on a command line
   or in the applet configuration. A plain-text fallback exists for systems without KWallet.
4. *Test connection* shows the version, protocol, user and company, and fills the company list.

**Or sign in with the password**: Settings → *Connection* → *Sign in with: Password*. It goes through JSON-RPC
(`common.authenticate` + `execute_kw`), which every version from 14 to 20 still offers. It does not work for users with
two-step verification (Odoo then only accepts API keys) or on servers that removed the external API (module `rpc`).
The password is kept in KWallet under its own entry (`login@host/db (password)`).

The settings warn about the usual input mistakes: a key that is not 40 hexadecimal characters, or a login / key typed
with a non-Latin keyboard layout. Spaces and line breaks pasted with a key are dropped.

*Demo mode* shows sample data without a server.

## How it works

```
package/contents/
  code/period.js     to-date periods, like-for-like comparison, bucketing (pure JS)
  code/odoo.js       OdooAdapter: transport, version detection, aggregation, probing, deep links
  code/cards.js      card registry: data side of every card (+ presets, KPIs, alerts, demo data)
  code/cache.js      offline cache (QtQuick.LocalStorage / SQLite)
  code/format.js     locale-aware money / number / percent formatting
  code/wallet.sh     KWallet bridge (kwallet-query, kdialog, kwalletd6 over D-Bus)
  ui/Dashboard.qml   state machine: connect → probe → refresh, cache, KPIs, alerts, notifications
  ui/BentoGrid.qml   responsive first-fit grid (columns follow width, mirrored in RTL)
  ui/cards/*.qml     one view per card
```

**Compatibility decisions (checked against Odoo 18, 19 and 20 sources; used live on Odoo 19 and 20)**

| Concern | Odoo ≤ 18 | Odoo 19 | Odoo 20 |
|---|---|---|---|
| Transport | JSON-RPC `execute_kw` | JSON-2 `/json/2/<model>/<method>` (bearer key) | JSON-2 |
| Grouping | `read_group(fields, lazy=False)` | `formatted_read_group` (`read_group` deprecated) | `formatted_read_group` (`read_group` has a new signature) |
| Read access probe | `check_access_rights` (`has_access` on 18) | `has_access` | `has_access` (`check_access_rights` removed) |
| Links | `/web#action=…` (< 17.2) | `/odoo/action-…` | `/odoo/action-…` |

The adapter starts from the version (`/web/webclient/version_info`, no login needed) and falls back
automatically when a method is missing or refuses its arguments. Amounts come from report models or
company-currency fields (`sale.report.price_total`, `account.move.line.amount_residual`), so multi-currency
data adds up correctly. One active company at a time (`allowed_company_ids`), chosen in the settings.

**Cards hide themselves** when their models are missing (`ir.model`) or not readable (access probe),
or when a fetch returns an access error. No admin rights are needed.

**Periods are to-date and like-for-like**: today until now vs yesterday until the same time; this week
vs last week at the same offset; this month vs last month at the same day (clamped).

## Adding a card

1. Add an object to `CARDS` in `contents/code/cards.js`: `id`, `group`, `module`, `view`, `models`, `span`,
   `fetch(client, period)`, `kpis(vm)`, `alerts(vm)`, `demo(period)`. Use `client.group()` / `client.count()`
   so the work stays on the server.
2. Create `contents/ui/cards/<View>.qml` with `property var vm`, `property var dash`, `title`, `iconName`.
3. Add its title to `cardTitle()` in `Dashboard.qml` and `ConfigCards.qml`, run `tools/i18n.sh`, translate `po/ar.po`.

## Tests

```sh
node tests/unit.mjs                                   # offline: periods, versions, links, card contracts
ODOO_URL=http://localhost:8019 node tests/live.mjs    # version probe only
ODOO_URL=… ODOO_DB=… ODOO_LOGIN=… ODOO_API_KEY=… node tests/live.mjs   # full: connect, probe, fetch every card × period
```

The tests load the same `.js` files the widget uses (see `tests/harness.mjs`).

## Roadmap

- **Phase 2** (done): CRM funnel, inventory, POS, revenue vs expenses, receivables aging; sections by business
  area, installed-app detection, arranging on the widget (drag and drop, sizes, hide / add).
- **Phase 3** (started: top customers/products): several server profiles, targets with run-rate forecast,
  approvals inbox, unusual-day hints, diagnostics page.
- **Phase 4** (optional): native helper (QtKeychain, KRunner `odoo S00123`), store.kde.org release (`tools/package.sh`).

## License

GPL-3.0-or-later — see [LICENSE](LICENSE). Odoo is a trademark of Odoo S.A.; this project is not affiliated with it.
