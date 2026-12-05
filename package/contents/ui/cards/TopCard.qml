import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

// sale: best customers / products over the period (top 5 by amount, server-side ordered).
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Top customers & products")
    readonly property string iconName: "games-highscores"

    property bool showProducts: false
    readonly property var rows: (showProducts ? d.products : d.customers) || []
    readonly property real maxAmount: Math.max(1, ...rows.map(r => r.amount || 0))
    readonly property int rowsFit: Math.max(1, Math.floor((height - Kirigami.Units.gridUnit * 1.8) / (Kirigami.Units.gridUnit * 1.25)))

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        // segmented switch: customers | products
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: [i18n("Customers"), i18n("Products")]
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool active: (index === 1) === card.showProducts
                    Layout.fillWidth: true
                    implicitHeight: segLabel.implicitHeight + Kirigami.Units.smallSpacing
                    radius: height / 2
                    color: active ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                                            Kirigami.Theme.highlightColor.b, 0.3)
                                  : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                                            Kirigami.Theme.textColor.b, 0.06)
                    PlasmaComponents.Label {
                        id: segLabel
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        font.weight: parent.active ? Font.DemiBold : Font.Normal
                    }
                    TapHandler { onTapped: card.showProducts = index === 1 }
                }
            }
        }

        Repeater {
            model: card.rows.slice(0, card.rowsFit)
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                Layout.fillWidth: true
                implicitHeight: Kirigami.Units.gridUnit * 1.15

                // proportional bar behind the row (anchors mirror in RTL)
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: Math.max(2, parent.width * (row.modelData.amount || 0) / card.maxAmount)
                    radius: 3
                    color: Kirigami.Theme.highlightColor
                    opacity: rowHover.hovered && row.modelData.url ? 0.3 : 0.15
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    anchors.rightMargin: Kirigami.Units.smallSpacing
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label {
                        text: Number(row.index + 1).toLocaleString(Qt.locale(), "f", 0)
                        opacity: 0.5
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: row.modelData.label
                        elide: Text.ElideRight
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                    PlasmaComponents.Label {
                        text: card.dash ? card.dash.money(row.modelData.amount) : ""
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        font.features: { "tnum": 1 }
                    }
                }
                HoverHandler { id: rowHover; cursorShape: row.modelData.url ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler { onTapped: if (row.modelData.url && card.dash) card.dash.open(row.modelData.url) }
            }
        }
        PlasmaComponents.Label {
            visible: card.rows.length === 0
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: i18n("No sales in this period")
            opacity: 0.6
        }
        Item { Layout.fillHeight: true }
    }
}
