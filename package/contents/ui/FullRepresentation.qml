import QtQuick
import QtQml
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras

Item {
    id: full
    property var dash

    Layout.minimumWidth: Kirigami.Units.gridUnit * 12
    Layout.minimumHeight: Kirigami.Units.gridUnit * 9
    Layout.preferredWidth: Kirigami.Units.gridUnit * 36
    Layout.preferredHeight: Kirigami.Units.gridUnit * 26

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.largeSpacing

        // ── header ──
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: Plasmoid.icon
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: Kirigami.Units.iconSizes.medium
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    text: full.dash.companyName || i18n("Odoo Pulse")
                    elide: Text.ElideRight
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    font: Kirigami.Theme.smallFont
                    opacity: 0.65
                    elide: Text.ElideRight
                    text: {
                        full.dash.tick; // re-evaluate periodically
                        const parts = [];
                        if (full.dash.status === "connecting") parts.push(i18n("Connecting…"));
                        else if (full.dash.status === "offline") parts.push(i18n("Offline"));
                        const u = full.dash.updatedText();
                        if (u) parts.push(u);
                        if (full.dash.versionLabel) parts.push("Odoo " + full.dash.versionLabel);
                        return parts.join(" · ");
                    }
                }
            }

            // period switcher (segmented)
            Row {
                spacing: 0
                visible: full.width > Kirigami.Units.gridUnit * 20
                Repeater {
                    model: [
                        { id: "today", label: i18n("Today") },
                        { id: "week", label: i18n("Week") },
                        { id: "month", label: i18n("Month") }
                    ]
                    delegate: PlasmaComponents.ToolButton {
                        required property var modelData
                        text: modelData.label
                        checkable: true
                        checked: full.dash.cfg.period === modelData.id
                        onClicked: full.dash.setPeriod(modelData.id)
                    }
                }
            }
            PlasmaComponents.ComboBox {
                visible: full.width <= Kirigami.Units.gridUnit * 20
                model: [i18n("Today"), i18n("Week"), i18n("Month")]
                currentIndex: ["today", "week", "month"].indexOf(full.dash.cfg.period)
                onActivated: index => full.dash.setPeriod(["today", "week", "month"][index])
            }

            PlasmaComponents.ToolButton {
                id: addButton
                visible: full.dash.addableIds.length > 0 && !full.dash.editMode
                icon.name: "list-add"
                onClicked: {
                    const m = addMenu.createObject(addButton);
                    m.closed.connect(() => m.destroy());
                    m.popup(addButton, 0, addButton.height);
                }
                PlasmaComponents.ToolTip { text: i18n("Add card") }
            }
            PlasmaComponents.ToolButton {
                visible: full.dash.configured
                icon.name: "transform-move"
                checkable: true
                checked: full.dash.editMode
                onToggled: full.dash.editMode = checked
                PlasmaComponents.ToolTip { text: i18n("Arrange cards") }
            }
            PlasmaComponents.ToolButton {
                visible: full.dash.configured && full.dash.visibleIds.length > 0
                icon.name: "view-fullscreen"
                onClicked: full.dash.present("")
                PlasmaComponents.ToolTip { text: i18n("Full screen") }
            }
            PlasmaComponents.ToolButton {
                icon.name: full.dash.privacy ? "view-hidden" : "view-visible"
                onClicked: Plasmoid.configuration.privacyMode = !Plasmoid.configuration.privacyMode
                PlasmaComponents.ToolTip { text: i18n("Privacy mode: hide amounts") }
            }
            PlasmaComponents.ToolButton {
                icon.name: "view-refresh"
                enabled: !full.dash.busy && full.dash.configured
                onClicked: full.dash.refresh()
                PlasmaComponents.ToolTip { text: i18n("Refresh now") }
                RotationAnimator on rotation {
                    running: full.dash.busy
                    from: 0; to: 360; loops: Animation.Infinite; duration: 1000
                    onRunningChanged: if (!running) parent.rotation = 0
                }
            }
            PlasmaComponents.ToolButton {
                icon.name: "internet-web-browser"
                visible: !full.dash.demo && full.dash.serverUrl !== ""
                onClicked: full.dash.open(full.dash.homeUrl)
                PlasmaComponents.ToolTip { text: i18n("Open Odoo") }
            }
        }

        // ── banners ──
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: full.dash.status === "offline" || full.dash.status === "error" || full.dash.status === "nokey"
            type: full.dash.status === "offline" ? Kirigami.MessageType.Warning : Kirigami.MessageType.Error
            text: full.dash.status === "offline"
                  ? i18n("Cannot reach the Odoo server. Showing the last data received; retrying automatically.")
                  : full.dash.status === "nokey"
                    ? (full.dash.cfg.authMethod === "password"
                       ? i18n("No password stored. Set it in the widget settings.")
                       : i18n("No API key found. Set it in the widget settings (stored in KWallet)."))
                    : full.dash.errorKind === "auth"
                      ? (full.dash.cfg.authMethod === "password"
                         ? i18n("Odoo rejected the login or password. Users with two-step verification must use an API key.")
                         : i18n("Odoo rejected the login or API key. Check them in the widget settings."))
                      : i18n("Odoo refused the request: %1", full.dash.errorText)
            actions: [
                Kirigami.Action {
                    text: i18n("Settings…")
                    icon.name: "configure"
                    visible: full.dash.status !== "offline"
                    onTriggered: Plasmoid.internalAction("configure").trigger()
                },
                Kirigami.Action {
                    text: i18n("Retry")
                    icon.name: "view-refresh"
                    onTriggered: full.dash.start()
                }
            ]
        }

        // ── arranging: hint, hidden cards to bring back, done ──
        Loader {
            Layout.fillWidth: true
            active: full.dash.editMode
            visible: active
            sourceComponent: Rectangle {
                implicitHeight: editRow.implicitHeight + Kirigami.Units.smallSpacing * 2
                radius: Kirigami.Units.cornerRadius
                color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                               Kirigami.Theme.highlightColor.b, 0.15)
                Flow {
                    id: editRow
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                              margins: Kirigami.Units.smallSpacing }
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label {
                        height: doneButton.height
                        verticalAlignment: Text.AlignVCenter
                        text: full.dash.addableIds.length
                              ? i18n("Drag cards to move them. Hidden cards:")
                              : i18n("Drag cards to move them; use ⋯ to resize or hide.")
                    }
                    Repeater {
                        model: full.dash.addableIds
                        delegate: PlasmaComponents.Button {
                            required property string modelData
                            icon.name: "list-add"
                            text: full.dash.cardTitle(modelData)
                            onClicked: full.dash.showCard(modelData)
                        }
                    }
                    PlasmaComponents.Button {
                        id: doneButton
                        icon.name: "dialog-ok"
                        text: i18n("Done")
                        onClicked: full.dash.editMode = false
                    }
                }
            }
        }

        // ── pages: one tab per section ──
        RowLayout {
            Layout.fillWidth: true
            visible: full.dash.paged && full.dash.configured && full.dash.visibleIds.length > 0
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents.TabBar {
                id: tabs
                Layout.fillWidth: true
                currentIndex: full.dash.pageIndex
                Repeater {
                    model: full.dash.paged ? full.dash.sections : []
                    delegate: PlasmaComponents.TabButton {
                        required property var modelData
                        required property int index
                        // explicit equal widths (the style's implicit width loops inside TabBar)
                        width: tabs.width / Math.max(1, full.dash.sections.length)
                        icon.name: full.dash.groupIcon(modelData.group)
                        text: full.dash.groupTitle(modelData.group) + (full.dash.sections.length > 3 ? "" : "  " + modelData.ids.length)
                        onClicked: full.dash.setPage(index)
                    }
                }
                // mouse wheel over the tabs flips pages
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse
                    onWheel: event => full.dash.setPage(full.dash.pageIndex + (event.angleDelta.y < 0 ? 1 : -1))
                }
            }
            PlasmaComponents.ToolButton {
                visible: full.dash.editMode
                icon.name: full.LayoutMirroring.enabled ? "go-next" : "go-previous"
                enabled: full.dash.pageIndex > 0
                onClicked: full.dash.moveGroup(full.dash.sections[full.dash.pageIndex].group, -1)
                PlasmaComponents.ToolTip { text: i18n("Move page earlier") }
            }
            PlasmaComponents.ToolButton {
                visible: full.dash.editMode
                icon.name: full.LayoutMirroring.enabled ? "go-previous" : "go-next"
                enabled: full.dash.pageIndex < full.dash.sections.length - 1
                onClicked: full.dash.moveGroup(full.dash.sections[full.dash.pageIndex].group, 1)
                PlasmaComponents.ToolTip { text: i18n("Move page later") }
            }
        }

        // ── cards: one grid per business area (or a single grid) ──
        QQC2.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: full.dash.configured && full.dash.visibleIds.length > 0
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
            contentWidth: availableWidth
            contentHeight: body.implicitHeight

            ColumnLayout {
                id: body
                width: scroll.availableWidth
                spacing: Kirigami.Units.largeSpacing

                // one grid: everything (flat) or the current page (pages)
                BentoGrid {
                    id: pageGrid
                    visible: !full.dash.grouped || full.dash.paged
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    dash: full.dash
                    ids: full.dash.paged ? full.dash.pageIds : (full.dash.grouped ? [] : full.dash.visibleIds)
                    // short fade when another page comes in
                    NumberAnimation on opacity { id: pageFade; from: 0.2; to: 1; duration: Kirigami.Units.longDuration }
                    Connections {
                        target: full.dash
                        function onPageIndexChanged() { pageFade.restart(); scroll.QQC2.ScrollBar.vertical.position = 0; }
                    }
                }

                Repeater {
                    model: full.dash.grouped && !full.dash.paged ? full.dash.sections : []
                    delegate: ColumnLayout {
                        id: section
                        required property var modelData
                        required property int index
                        readonly property bool collapsed: full.dash.isCollapsed(modelData.group)
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: full.dash.groupIcon(section.modelData.group)
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: Kirigami.Units.iconSizes.small
                                opacity: 0.7
                            }
                            PlasmaComponents.Label {
                                text: full.dash.groupTitle(section.modelData.group)
                                font.weight: Font.DemiBold
                                opacity: 0.8
                            }
                            PlasmaComponents.Label {
                                visible: section.collapsed
                                text: "(" + section.modelData.ids.length + ")"
                                opacity: 0.5
                            }
                            Kirigami.Separator { Layout.fillWidth: true; opacity: 0.5 }
                            PlasmaComponents.ToolButton {
                                visible: full.dash.editMode
                                icon.name: "arrow-up"
                                enabled: section.index > 0
                                onClicked: full.dash.moveGroup(section.modelData.group, -1)
                                PlasmaComponents.ToolTip { text: i18n("Move section up") }
                            }
                            PlasmaComponents.ToolButton {
                                visible: full.dash.editMode
                                icon.name: "arrow-down"
                                enabled: section.index < full.dash.sections.length - 1
                                onClicked: full.dash.moveGroup(section.modelData.group, 1)
                                PlasmaComponents.ToolTip { text: i18n("Move section down") }
                            }
                            PlasmaComponents.ToolButton {
                                icon.name: section.collapsed ? (section.LayoutMirroring.enabled ? "arrow-left" : "arrow-right")
                                                             : "arrow-down"
                                onClicked: full.dash.toggleGroup(section.modelData.group)
                                PlasmaComponents.ToolTip { text: section.collapsed ? i18n("Expand") : i18n("Collapse") }
                            }
                        }
                        BentoGrid {
                            visible: !section.collapsed
                            Layout.fillWidth: true
                            Layout.preferredHeight: visible ? implicitHeight : 0
                            dash: full.dash
                            ids: section.modelData.ids
                        }
                    }
                }
            }
        }

        // ── empty states ──
        PlasmaExtras.PlaceholderMessage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !full.dash.configured
            iconName: "network-server-database"
            text: i18n("Connect to your Odoo")
            explanation: i18n("Enter your server, login and an API key. You can also try the demo mode first.")
            helpfulAction: Kirigami.Action {
                text: i18n("Configure…")
                icon.name: "configure"
                onTriggered: Plasmoid.internalAction("configure").trigger()
            }
        }
        PlasmaExtras.PlaceholderMessage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: full.dash.configured && full.dash.status === "ready" && full.dash.visibleIds.length === 0
            iconName: "view-hidden"
            text: full.dash.addableIds.length ? i18n("All cards are hidden") : i18n("No cards available")
            explanation: full.dash.addableIds.length
                ? i18n("Bring back the cards you want with the “Add card” button.")
                : i18n("The cards need Odoo apps or access rights this user does not have.")
            helpfulAction: Kirigami.Action {
                enabled: full.dash.addableIds.length > 0
                text: i18n("Show all cards")
                icon.name: "list-add"
                onTriggered: full.dash.addableIds.forEach(id => full.dash.showCard(id))
            }
        }
    }

    Component {
        id: addMenu
        PlasmaComponents.Menu {
            id: menu
            Instantiator {
                model: full.dash.addableIds
                delegate: PlasmaComponents.MenuItem {
                    required property string modelData
                    text: full.dash.groupTitle((full.dash.cardGroup(modelData))) + " › " + full.dash.cardTitle(modelData)
                    icon.name: "list-add"
                    onTriggered: full.dash.showCard(modelData)
                }
                onObjectAdded: (index, object) => menu.insertItem(index, object)
                onObjectRemoved: (index, object) => menu.removeItem(object)
            }
        }
    }
}
