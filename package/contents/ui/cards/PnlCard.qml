import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../components"

// account: revenue vs expenses over the period (posted journal items), profit and margin.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Revenue vs Expenses")
    readonly property string iconName: "office-chart-line"
    readonly property real barScale: Math.max(1, Math.abs(d.revenue || 0), Math.abs(d.expenses || 0))

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents.Label {
                text: card.dash ? card.dash.money(card.d.profit) : ""
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.6
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: (card.d.profit || 0) < 0 ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
            }
            TrendBadge {
                small: true
                ratio: card.d.growth
                text: card.dash ? (card.dash.percent(card.d.growth) || "") : ""
            }
            Item { Layout.fillWidth: true }
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: card.d.margin === null || card.d.margin === undefined ? i18n("Profit")
                : i18n("Profit · margin %1", card.dash ? card.dash.percent(card.d.margin).replace("+", "") : "")
            font: Kirigami.Theme.smallFont
            opacity: 0.65
            elide: Text.ElideRight
        }
        Item { Layout.fillHeight: true }

        Repeater {
            model: [
                { label: i18n("Revenue"), value: card.d.revenue || 0, color: Kirigami.Theme.positiveTextColor },
                { label: i18n("Expenses"), value: card.d.expenses || 0, color: Kirigami.Theme.negativeTextColor }
            ]
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents.Label { Layout.fillWidth: true; text: modelData.label; opacity: 0.75; font: Kirigami.Theme.smallFont }
                    PlasmaComponents.Label {
                        text: card.dash ? card.dash.money(modelData.value) : ""
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        font.features: { "tnum": 1 }
                    }
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.smallSpacing * 1.5
                    Rectangle { anchors.fill: parent; radius: height / 2; color: Kirigami.Theme.textColor; opacity: 0.06 }
                    Rectangle {
                        anchors.left: parent.left
                        height: parent.height
                        radius: height / 2
                        width: Math.max(2, parent.width * Math.abs(modelData.value) / card.barScale)
                        color: modelData.color
                        Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }
    }
}
