import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: plasmoidRoot

    Dashboard { id: dashboard }

    // full screen presentation window, created only while presenting
    Loader {
        active: dashboard.presenting
        sourceComponent: Presenter { dash: dashboard }
        onLoaded: { item.show(); item.requestActivate(); }
    }

    // own icon shipped in the package (theme icon as fallback in metadata.json)
    Plasmoid.icon: Qt.resolvedUrl("../icons/odoo-pulse.svg")
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground
    Plasmoid.configurationRequired: !dashboard.configured
    Plasmoid.status: dashboard.alertCount > 0 ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus

    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar ? fullRepresentation : compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 12
    switchHeight: Kirigami.Units.gridUnit * 8

    toolTipMainText: dashboard.companyName || i18n("Odoo Pulse")
    toolTipSubText: {
        dashboard.tick;
        const lines = [];
        const id = Plasmoid.configuration.compactKpi;
        if (dashboard.kpi(id)) {
            const k = dashboard.kpi(id);
            const d = k.delta !== undefined ? dashboard.percent(k.delta) : null;
            lines.push(dashboard.kpiLabel(id) + ": " + dashboard.kpiText(id) + (d ? "  (" + d + ")" : ""));
        }
        dashboard.alerts.forEach(a => lines.push("⚠ " + dashboard.alertText(a)));
        const u = dashboard.updatedText();
        if (u) lines.push(u);
        if (dashboard.status === "offline") lines.push(i18n("Offline – showing cached data"));
        return lines.join("\n");
    }

    compactRepresentation: CompactRepresentation { dash: dashboard; plasmoidItem: plasmoidRoot }
    fullRepresentation: FullRepresentation { dash: dashboard }

    onExpandedChanged: if (plasmoidRoot.expanded) dashboard.refreshIfStale()

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh")
            icon.name: "view-refresh"
            enabled: dashboard.configured
            onTriggered: dashboard.refresh()
        },
        PlasmaCore.Action {
            text: i18n("Open Odoo")
            icon.name: "internet-web-browser"
            visible: !dashboard.demo && dashboard.serverUrl !== ""
            onTriggered: dashboard.open(dashboard.homeUrl)
        },
        PlasmaCore.Action {
            text: i18n("Full screen")
            icon.name: "view-fullscreen"
            enabled: dashboard.configured && dashboard.visibleIds.length > 0
            onTriggered: dashboard.present("")
        },
        PlasmaCore.Action {
            text: i18n("Privacy mode")
            icon.name: "view-hidden"
            checkable: true
            checked: Plasmoid.configuration.privacyMode
            onTriggered: Plasmoid.configuration.privacyMode = checked
        }
    ]
}
