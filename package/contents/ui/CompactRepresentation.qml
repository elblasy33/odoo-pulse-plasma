import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import "components"

// Panel view: icon + one chosen KPI (+ growth) and a red dot when something is overdue.
MouseArea {
    id: compact
    property var dash
    property var plasmoidItem

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property string kpiId: Plasmoid.configuration.compactKpi
    readonly property var kpi: dash.kpi(kpiId)
    readonly property bool showText: Plasmoid.formFactor === PlasmaCore.Types.Horizontal && dash.configured

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onClicked: mouse => {
        if (mouse.button === Qt.MiddleButton) dash.refresh();
        else plasmoidItem.expanded = !plasmoidItem.expanded;
    }

    // size hints only in a horizontal panel; on the desktop the containment decides the size
    Layout.minimumWidth: showText ? row.implicitWidth : -1
    Layout.preferredWidth: showText ? row.implicitWidth : -1

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            id: icon
            Layout.fillHeight: true
            Layout.preferredWidth: height
            source: Plasmoid.icon
            active: compact.containsMouse

            Rectangle {
                visible: compact.dash.alertCount > 0
                anchors.top: parent.top
                anchors.right: parent.right
                width: Math.round(Math.min(Math.max(6, parent.width * 0.3), Kirigami.Units.iconSizes.small * 0.75))
                height: width
                radius: width / 2
                color: Kirigami.Theme.negativeTextColor
                border.color: Kirigami.Theme.backgroundColor
                border.width: 1
            }
            Rectangle {
                visible: compact.dash.status === "offline" || compact.dash.status === "error"
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: Math.round(Math.min(Math.max(5, parent.width * 0.25), Kirigami.Units.iconSizes.small * 0.6))
                height: width
                radius: width / 2
                color: Kirigami.Theme.disabledTextColor
            }
        }
        PlasmaComponents.Label {
            visible: compact.showText
            text: compact.dash.kpiText(compact.kpiId)
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            Layout.fillHeight: true
            verticalAlignment: Text.AlignVCenter
        }
        TrendBadge {
            visible: compact.showText && compact.kpi && compact.kpi.delta !== undefined
            small: true
            ratio: compact.kpi ? compact.kpi.delta : 0
            text: compact.kpi ? (compact.dash.percent(compact.kpi.delta) || "") : ""
        }
    }
}
