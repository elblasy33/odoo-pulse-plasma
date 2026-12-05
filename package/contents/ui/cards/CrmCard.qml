import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../components"

// crm: open pipeline by stage (expected revenue), weighted total, won in the period.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("CRM pipeline")
    readonly property string iconName: "office-chart-bar"

    readonly property var stages: d.stages || []
    readonly property real maxAmount: Math.max(1, ...stages.map(s => s.amount || 0))
    readonly property int rowsFit: Math.max(1, Math.floor((height - Kirigami.Units.gridUnit * 3.2) / (Kirigami.Units.gridUnit * 1.15)))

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
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18n("weighted %1", card.dash ? card.dash.money(card.d.weighted) : "")
                opacity: 0.7
                elide: Text.ElideRight
            }
        }

        // funnel: one bar per stage, widest = largest amount
        Repeater {
            model: card.stages.slice(0, card.rowsFit)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                PlasmaComponents.Label {
                    Layout.preferredWidth: card.width * 0.28
                    text: modelData.label
                    elide: Text.ElideRight
                    opacity: 0.8
                    font: Kirigami.Theme.smallFont
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 0.8
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 3
                        color: Kirigami.Theme.textColor
                        opacity: 0.06
                    }
                    Rectangle {
                        height: parent.height
                        // anchors mirror themselves in right-to-left layouts
                        anchors.left: parent.left
                        width: Math.max(2, parent.width * (modelData.amount || 0) / card.maxAmount)
                        radius: height / 3
                        color: Kirigami.Theme.highlightColor
                        opacity: 0.85
                        Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
                    }
                }
                PlasmaComponents.Label {
                    Layout.preferredWidth: card.width * 0.2
                    horizontalAlignment: Text.AlignRight
                    text: card.dash ? card.dash.money(modelData.amount) : ""
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    font.features: { "tnum": 1 }
                    elide: Text.ElideLeft
                }
            }
        }
        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "view-list-details"
                value: card.dash ? card.dash.integer(card.d.count) : ""
                label: i18n("opportunities")
                url: card.d.links ? card.d.links.main || "" : ""
            }
            ActionChip {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                iconName: "games-highscores"
                value: card.dash ? card.dash.integer(card.d.wonCount) : ""
                label: i18n("won · %1", card.dash ? card.dash.money(card.d.wonAmount) : "")
                url: card.d.links ? card.d.links.main || "" : ""
            }
        }
    }
}
