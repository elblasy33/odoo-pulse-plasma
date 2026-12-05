import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import "../../code/cards.js" as Cards

// Cards page: which cards, in which business-area section, in what order and size.
// Writes the same keys the widget writes when cards are arranged directly on it.
KCM.SimpleKCM {
    id: page

    property string cfg_preset: "auto"
    property var cfg_cardOrder: []
    property var cfg_hiddenCards: []
    property var cfg_cardSizes: []
    property string cfg_groupMode: "pages"
    property var cfg_groupOrder: []
    property var cfg_collapsedGroups: []
    property var cfg_cardGroups: []
    property var cfg_cardStatus: []
    property string cfg_compactKpi: "sales.total"
    property string cfg_period: "today"

    // working copy
    property var order: []
    property var hidden: []
    readonly property var groups: Cards.groupOrder(cfg_groupOrder)
    readonly property var status: {
        const out = {};
        Cards.list(cfg_cardStatus).forEach(e => { const p = e.split("="); out[p[0]] = p[1]; });
        return out;
    }

    function load() {
        const l = Cards.resolveLayout(cfg_preset, cfg_cardOrder, cfg_hiddenCards);
        order = l.order;
        hidden = l.hidden;
    }
    function commit(o, h) {
        order = o;
        hidden = h;
        cfg_cardOrder = o;
        cfg_hiddenCards = h;
        cfg_preset = "auto";
    }
    Component.onCompleted: load()

    function idsOf(group) { return order.filter(id => Cards.groupOf(id, cfg_cardGroups) === group); }
    function setShown(id, on) {
        commit(order, on ? hidden.filter(x => x !== id) : hidden.concat([id]));
    }
    function moveWithin(group, id, delta) {
        const peers = idsOf(group);
        commit(Cards.moveStep(order, peers, id, delta), hidden);
    }
    function moveGroup(group, delta) {
        const o = groups.slice();
        const i = o.indexOf(group), j = i + delta;
        if (j < 0 || j >= o.length) return;
        o[i] = o[j]; o[j] = group;
        cfg_groupOrder = o;
    }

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
    function groupTitle(g) {
        switch (g) {
        case "sales": return i18n("Sales");
        case "finance": return i18n("Finance");
        case "operations": return i18n("Operations");
        case "productivity": return i18n("My work");
        }
        return g;
    }
    function appTitle(module) {
        switch (module) {
        case "sale": return i18n("Sales");
        case "account": return i18n("Invoicing / Accounting");
        case "crm": return i18n("CRM");
        case "stock": return i18n("Inventory");
        case "point_of_sale": return i18n("Point of Sale");
        case "mail": return i18n("Discuss");
        }
        return module;
    }
    function statusText(id) {
        const card = Cards.byId(id);
        switch (status[id]) {
        case "ok": return i18n("Available");
        case "nomodule": return i18n("App not installed: %1", appTitle(card.module));
        case "denied": return i18n("No access for this user");
        case "nouser": return i18n("Needs a signed-in user");
        case "error": return i18n("Could not be checked");
        }
        return i18n("Not checked yet (needs app: %1)", appTitle(card.module));
    }
    function kpiTitle(id) {
        switch (id) {
        case "sales.total": return i18n("Sales over the period");
        case "sales.toInvoice": return i18n("Orders to invoice");
        case "receivables.overdue": return i18n("Overdue receivables");
        case "receivables.net": return i18n("Net position (receivables − payables)");
        case "activities.overdue": return i18n("Overdue activities");
        case "crm.pipeline": return i18n("Open pipeline (expected revenue)");
        case "crm.weighted": return i18n("Weighted pipeline");
        case "stock.late": return i18n("Late transfers");
        case "stock.ready": return i18n("Transfers ready to process");
        case "pos.total": return i18n("Point of Sale over the period");
        case "pnl.profit": return i18n("Profit over the period");
        case "aging.over90": return i18n("Receivables over 90 days");
        }
        return id;
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            RowLayout {
                Kirigami.FormData.label: i18n("Start from:")
                QQC2.ComboBox {
                    id: templateBox
                    implicitContentWidthPolicy: QQC2.ComboBox.WidestText
                    textRole: "text"
                    valueRole: "value"
                    model: [
                        { value: "auto", text: i18n("Everything installed on the server") },
                        { value: "executive", text: i18n("Executive (sales, profit, cash, pipeline)") },
                        { value: "sales", text: i18n("Sales manager") },
                        { value: "finance", text: i18n("Finance") },
                        { value: "operations", text: i18n("Operations (inventory, POS)") }
                    ]
                }
                QQC2.Button {
                    text: i18n("Apply")
                    icon.name: "dialog-ok-apply"
                    onClicked: {
                        const l = templateBox.currentValue === "auto"
                            ? { order: Cards.normalizeOrder(page.order), hidden: [] }
                            : Cards.presetLayout(templateBox.currentValue);
                        page.commit(l.order, l.hidden);
                    }
                }
            }
            QQC2.Label {
                Layout.maximumWidth: Kirigami.Units.gridUnit * 24
                wrapMode: Text.WordWrap
                font: Kirigami.Theme.smallFont
                opacity: 0.75
                text: i18n("A template only fills the list below; adjust it freely afterwards. Cards whose Odoo app is not installed, or that this user may not read, never show up.")
            }

            QQC2.ButtonGroup { id: modeGroup }
            QQC2.RadioButton {
                Kirigami.FormData.label: i18n("Display:")
                text: i18n("One page per section (tabs)")
                checked: page.cfg_groupMode === "pages"
                QQC2.ButtonGroup.group: modeGroup
                onToggled: if (checked) page.cfg_groupMode = "pages"
            }
            QQC2.RadioButton {
                text: i18n("All sections, one under the other")
                checked: page.cfg_groupMode === "sections"
                QQC2.ButtonGroup.group: modeGroup
                onToggled: if (checked) page.cfg_groupMode = "sections"
            }
            QQC2.RadioButton {
                text: i18n("One grid")
                checked: page.cfg_groupMode === "flat"
                QQC2.ButtonGroup.group: modeGroup
                onToggled: if (checked) page.cfg_groupMode = "flat"
            }
        }

        // one block per business area
        Repeater {
            model: page.groups
            delegate: ColumnLayout {
                id: groupBlock
                required property string modelData
                required property int index
                readonly property var ids: page.idsOf(modelData)
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Kirigami.Heading {
                        level: 4
                        text: page.groupTitle(groupBlock.modelData)
                    }
                    Kirigami.Separator { Layout.fillWidth: true }
                    QQC2.ToolButton {
                        icon.name: "arrow-up"
                        enabled: groupBlock.index > 0
                        onClicked: page.moveGroup(groupBlock.modelData, -1)
                        QQC2.ToolTip.text: i18n("Move section up")
                        QQC2.ToolTip.visible: hovered
                    }
                    QQC2.ToolButton {
                        icon.name: "arrow-down"
                        enabled: groupBlock.index < page.groups.length - 1
                        onClicked: page.moveGroup(groupBlock.modelData, 1)
                        QQC2.ToolTip.text: i18n("Move section down")
                        QQC2.ToolTip.visible: hovered
                    }
                }

                Repeater {
                    model: groupBlock.ids
                    delegate: RowLayout {
                        id: row
                        required property string modelData
                        required property int index
                        readonly property bool installed: page.status[modelData] !== "nomodule"
                                                          && page.status[modelData] !== "denied"
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        QQC2.CheckBox {
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                            text: page.cardTitle(row.modelData)
                            checked: page.hidden.indexOf(row.modelData) < 0
                            enabled: row.installed
                            onToggled: page.setShown(row.modelData, checked)
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: page.statusText(row.modelData)
                            elide: Text.ElideRight
                            font: Kirigami.Theme.smallFont
                            color: page.status[row.modelData] === "ok" ? Kirigami.Theme.positiveTextColor
                                 : row.installed ? Kirigami.Theme.disabledTextColor : Kirigami.Theme.neutralTextColor
                        }
                        QQC2.ComboBox {
                            enabled: row.installed
                            textRole: "text"
                            valueRole: "value"
                            model: Cards.GROUPS.map(g => ({ value: g, text: page.groupTitle(g) }))
                            Component.onCompleted: currentIndex = indexOfValue(Cards.groupOf(row.modelData, page.cfg_cardGroups))
                            onActivated: page.cfg_cardGroups = Cards.withGroup(page.cfg_cardGroups, row.modelData, currentValue)
                            QQC2.ToolTip.text: i18n("Section / page of this card")
                            QQC2.ToolTip.visible: hovered
                        }
                        QQC2.ComboBox {
                            enabled: row.installed
                            textRole: "text"
                            valueRole: "value"
                            model: [
                                { value: "1x1", text: i18n("Small") },
                                { value: "2x1", text: i18n("Wide") },
                                { value: "1x2", text: i18n("Tall") },
                                { value: "2x2", text: i18n("Large") }
                            ]
                            Component.onCompleted: currentIndex = indexOfValue(Cards.sizeOf(row.modelData, page.cfg_cardSizes))
                            onActivated: page.cfg_cardSizes = Cards.withSize(page.cfg_cardSizes, row.modelData, currentValue)
                        }
                        QQC2.ToolButton {
                            icon.name: "arrow-up"
                            enabled: row.index > 0
                            onClicked: page.moveWithin(groupBlock.modelData, row.modelData, -1)
                        }
                        QQC2.ToolButton {
                            icon.name: "arrow-down"
                            enabled: row.index < groupBlock.ids.length - 1
                            onClicked: page.moveWithin(groupBlock.modelData, row.modelData, 1)
                        }
                    }
                }
            }
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Panel") }

            QQC2.ComboBox {
                Kirigami.FormData.label: i18n("Indicator in the panel:")
                implicitContentWidthPolicy: QQC2.ComboBox.WidestText
                textRole: "text"
                valueRole: "value"
                // only indicators whose card this server can provide (plus the current choice)
                model: Cards.KPI_IDS.filter(id => {
                    const st = page.status[id.split(".")[0]];
                    return (st !== "nomodule" && st !== "denied") || id === page.cfg_compactKpi;
                }).map(id => ({ value: id, text: page.kpiTitle(id) }))
                Component.onCompleted: currentIndex = indexOfValue(page.cfg_compactKpi)
                onActivated: page.cfg_compactKpi = currentValue
            }
            QQC2.ComboBox {
                Kirigami.FormData.label: i18n("Default period:")
                textRole: "text"
                valueRole: "value"
                model: [
                    { value: "today", text: i18n("Today") },
                    { value: "week", text: i18n("This week") },
                    { value: "month", text: i18n("This month") }
                ]
                Component.onCompleted: currentIndex = indexOfValue(page.cfg_period)
                onActivated: page.cfg_period = currentValue
            }
        }
    }
}
