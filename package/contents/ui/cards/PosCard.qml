import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.quickcharts as Charts
import "../components"

// point_of_sale: sales over the period (bars per hour/day), growth, orders, average ticket, open sessions.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Point of Sale")
    readonly property string iconName: "view-barcode-qr"

    readonly property var series: (d.series || []).map(v => v === null ? 0 : v)
    readonly property real maxValue: Math.max(1, ...series)

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            PlasmaComponents.Label {
                text: card.dash ? card.dash.money(card.d.total) : ""
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.7
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
            TrendBadge {
                ratio: card.d.growth
                text: card.dash ? (card.dash.percent(card.d.growth) || "") : ""
            }
            Item { Layout.fillWidth: true }
        }

        Charts.BarChart {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 1.5
            spacing: 2
            radius: 2
            yRange { from: 0; to: card.maxValue * 1.1; automatic: false }
            valueSources: Charts.ArraySource { array: card.series }
            colorSource: Charts.SingleValueSource { value: Kirigami.Theme.highlightColor }
            backgroundColor: "transparent"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "view-list-details"
                value: card.dash ? card.dash.integer(card.d.orders) : ""
                label: i18n("orders · avg %1", card.dash ? card.dash.money(card.d.average) : "")
                url: card.d.links ? card.d.links.main || "" : ""
            }
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "system-switch-user"
                value: card.dash ? card.dash.integer(card.d.openSessions) : ""
                label: i18n("open sessions")
                url: card.d.links ? card.d.links.sessions || "" : ""
            }
        }
    }
}
