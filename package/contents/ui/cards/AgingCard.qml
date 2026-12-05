import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

// account: open receivables by age of the due date (not due, 1–30, 31–60, 61–90, 90+ days).
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Receivables aging")
    readonly property string iconName: "view-calendar-timeline"

    readonly property var buckets: d.buckets || [0, 0, 0, 0, 0]
    readonly property real maxValue: Math.max(1, ...buckets.map(v => Math.abs(v)))
    readonly property var labels: [i18nc("receivables not yet due", "Not due"), "1–30", "31–60", "61–90", "90+"]
    // green → amber → red as invoices get older
    readonly property var colors: [Kirigami.Theme.positiveTextColor, Kirigami.Theme.neutralTextColor,
        Qt.tint(Kirigami.Theme.neutralTextColor, Qt.rgba(1, 0, 0, 0.35)),
        Qt.tint(Kirigami.Theme.negativeTextColor, Qt.rgba(1, 0.5, 0, 0.25)), Kirigami.Theme.negativeTextColor]

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.Label {
                text: card.dash ? card.dash.money(card.d.overdue) : ""
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize * 1.6
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: (card.d.overdue || 0) > 0 ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: i18n("overdue of %1", card.dash ? card.dash.money(card.d.total) : "")
                opacity: 0.7
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
            }
        }

        // vertical bars with labels (RowLayout mirrors itself in RTL)
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: 5
                delegate: ColumnLayout {
                    required property int index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    spacing: 2
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(parent.width, Kirigami.Units.gridUnit * 1.6)
                            height: Math.max(2, parent.height * Math.abs(card.buckets[index]) / card.maxValue)
                            radius: 3
                            color: card.colors[index]
                            Behavior on height { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
                        }
                    }
                    PlasmaComponents.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: card.labels[index]
                        font: Kirigami.Theme.smallFont
                        opacity: 0.7
                        elide: Text.ElideRight
                        Layout.maximumWidth: parent.width
                    }
                }
            }
        }
    }
}
