import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../components"

// sale: confirmed sales over the period (sale.report, company currency), growth vs the same span
// of the previous period, quotations waiting and orders to invoice.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Sales")
    readonly property string iconName: "view-currency-list"
    readonly property bool roomy: height > Kirigami.Units.gridUnit * 7

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            PlasmaComponents.Label {
                text: card.dash ? card.dash.money(card.d.total) : ""
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 2
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Kirigami.Theme.defaultFont.pixelSize
                Layout.maximumWidth: card.width * 0.65
                elide: Text.ElideRight
            }
            TrendBadge {
                ratio: card.d.growth
                text: card.dash ? (card.dash.percent(card.d.growth) || "") : ""
            }
            Item { Layout.fillWidth: true }
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: i18n("Previous period: %1", card.dash ? card.dash.money(card.d.previous) : "")
            font: Kirigami.Theme.smallFont
            opacity: 0.65
            elide: Text.ElideRight
        }

        Sparkline {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 1.5
            values: card.d.series || []
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "document-edit"
                value: card.dash ? card.dash.integer(card.d.quotations) : ""
                label: i18n("quotations")
                url: card.d.links ? card.d.links.quotations || "" : ""
            }
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "document-send"
                value: card.dash ? card.dash.integer(card.d.toInvoice) : ""
                label: i18n("to invoice")
                url: card.d.links ? card.d.links.toInvoice || "" : ""
            }
        }
    }
}
