import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../components"

// stock: transfers ready (receipts / deliveries), waiting, late, products to reorder.
Item {
    id: card
    property var vm: null
    readonly property var d: vm || ({})
    property var dash
    readonly property string title: i18n("Inventory")
    readonly property string iconName: "package"

    readonly property var rows: [
        { icon: "go-down", label: i18n("Receipts ready"), value: d.receipts, url: "main", warn: false },
        { icon: "go-up", label: i18n("Deliveries ready"), value: d.deliveries, url: "main", warn: false },
        { icon: "chronometer", label: i18n("Waiting"), value: d.waiting, url: "waiting", warn: false },
        { icon: "view-calendar-day", label: i18n("Late"), value: d.late, url: "late", warn: (d.late || 0) > 0 },
        { icon: "view-refresh", label: i18n("To reorder"), value: d.reorder, url: "reorder", warn: (d.reorder || 0) > 0 }
    ].filter(r => r.value !== null && r.value !== undefined)

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing / 2
        Repeater {
            model: card.rows
            delegate: ActionChip {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.maximumHeight: Kirigami.Units.gridUnit * 1.6
                iconName: modelData.icon
                value: card.dash ? card.dash.integer(modelData.value) : ""
                label: modelData.label
                warning: modelData.warn
                url: card.d.links ? card.d.links[modelData.url] || "" : ""
            }
        }
        Item { Layout.fillHeight: true }
    }
}
