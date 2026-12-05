import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.quickcharts as Charts

// mail.activity: my activities radar — overdue / today / planned as a donut.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("My activities")
    readonly property string iconName: "view-task"

    readonly property var parts: [
        { label: i18n("Overdue"), value: d.overdue || 0, color: Kirigami.Theme.negativeTextColor },
        { label: i18n("Today"), value: d.today || 0, color: Kirigami.Theme.neutralTextColor },
        { label: i18n("Planned"), value: d.planned || 0, color: Kirigami.Theme.positiveTextColor }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        Item {
            Layout.fillHeight: true
            Layout.preferredWidth: height
            Layout.maximumWidth: card.width * 0.45

            Charts.PieChart {
                id: pie
                anchors.fill: parent
                filled: false
                thickness: Math.max(6, width / 9)
                smoothEnds: true
                spacing: (card.d.total || 0) > 0 ? 1 : 0
                backgroundColor: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
                range { from: 0; to: Math.max(1, card.d.total || 0); automatic: false }
                valueSources: Charts.ArraySource { array: card.parts.map(p => p.value) }
                colorSource: Charts.ArraySource { array: card.parts.map(p => p.color) }
            }
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0
                PlasmaComponents.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: card.dash ? card.dash.integer(card.d.total) : ""
                    font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.5
                    font.weight: Font.Bold
                }
                PlasmaComponents.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: i18nc("total activities", "total")
                    font: Kirigami.Theme.smallFont
                    opacity: 0.6
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: card.parts
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Rectangle { width: 8; height: 8; radius: 4; color: modelData.color }
                    PlasmaComponents.Label { Layout.fillWidth: true; text: modelData.label; elide: Text.ElideRight; opacity: 0.8 }
                    PlasmaComponents.Label {
                        text: card.dash ? card.dash.integer(modelData.value) : ""
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Item { Layout.fillHeight: true }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                visible: (card.d.byModel || []).length > 0 && card.height > Kirigami.Units.gridUnit * 6
                text: (card.d.byModel || []).slice(0, 2).map(m => m.label + " · " + m.count).join("   ")
                font: Kirigami.Theme.smallFont
                opacity: 0.6
                elide: Text.ElideRight
            }
        }
    }
}
