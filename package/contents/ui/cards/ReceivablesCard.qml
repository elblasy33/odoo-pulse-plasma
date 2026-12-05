import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../components"

// account: open receivables vs payables (posted, unreconciled, company currency) with the overdue part.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Receivables vs Payables")
    readonly property string iconName: "wallet-open"
    readonly property bool wide: width > Kirigami.Units.gridUnit * 15
    readonly property real total: Math.max(1, (d.receivable || 0) + (d.payable || 0))

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        GridLayout {
            Layout.fillWidth: true
            columns: card.wide ? 2 : 1
            columnSpacing: Kirigami.Units.largeSpacing * 2
            rowSpacing: Kirigami.Units.smallSpacing

            Repeater {
                model: [
                    { label: i18n("Owed to us"), value: card.d.receivable, late: card.d.receivableOverdue,
                      color: Kirigami.Theme.positiveTextColor },
                    { label: i18n("We owe"), value: card.d.payable, late: card.d.payableOverdue,
                      color: Kirigami.Theme.neutralTextColor }
                ]
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 0
                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Rectangle { width: 8; height: 8; radius: 4; color: modelData.color }
                        PlasmaComponents.Label { text: modelData.label; opacity: 0.75; font: Kirigami.Theme.smallFont }
                    }
                    PlasmaComponents.Label {
                        text: card.dash ? card.dash.money(modelData.value) : ""
                        font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.6
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                    }
                    PlasmaComponents.Label {
                        visible: (modelData.late || 0) > 0
                        text: i18n("%1 overdue", card.dash ? card.dash.money(modelData.late) : "")
                        color: Kirigami.Theme.negativeTextColor
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
        }

        // proportion bar: receivables | payables (RowLayout mirrors itself in RTL)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.smallSpacing * 2
            Layout.maximumHeight: Kirigami.Units.smallSpacing * 2
            Layout.fillHeight: false
            spacing: 2
            Rectangle {
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.preferredWidth: Math.max(1, 1000 * (card.d.receivable || 0) / card.total)
                radius: height / 2
                color: Kirigami.Theme.positiveTextColor
            }
            Rectangle {
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.preferredWidth: Math.max(1, 1000 * (card.d.payable || 0) / card.total)
                radius: height / 2
                color: Kirigami.Theme.neutralTextColor
                opacity: 0.85
            }
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                warning: (card.d.lateInvoices || 0) > 0
                iconName: "view-calendar-day"
                value: card.dash ? card.dash.integer(card.d.lateInvoices) : ""
                label: i18n("late invoices")
                url: card.d.links ? card.d.links.receivable || "" : ""
            }
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "view-calendar-day"
                value: card.dash ? card.dash.integer(card.d.lateBills) : ""
                label: i18n("late bills")
                url: card.d.links ? card.d.links.payable || "" : ""
            }
        }
    }
}
