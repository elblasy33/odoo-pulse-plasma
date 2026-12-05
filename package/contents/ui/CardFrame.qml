import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

// Glass card shell: header (icon, title, state), body (card view loaded by file name), click → Odoo.
Item {
    id: frame
    property var dash
    property string cardId: ""
    property string view: ""
    property var cardState: ({})
    property bool editMode: false          // layout editing: drag to move, buttons to resize / hide
    property bool dropTarget: false        // a dragged card would land here
    property bool menuOpen: false
    property bool presentation: false      // shown full screen: no hover tools, no link hint
    // Body is created one event-loop turn after the frame has a window, and never torn down again.
    // Creating many themed items while plasmashell is still reparenting applets at login crashed
    // Kirigami's PlatformTheme (Plasma 6.x); an asynchronous Loader instead left stray items behind.
    property bool bodyReady: false
    function _armBody() { if (!bodyReady && Window.window) Qt.callLater(() => { if (frame.Window.window) frame.bodyReady = true; }); }
    Window.onWindowChanged: _armBody()
    Component.onCompleted: _armBody()
    readonly property var vm: cardState ? cardState.vm : null
    readonly property bool loading: !!(cardState && cardState.loading)
    readonly property bool hasError: !!(cardState && cardState.error)
    readonly property string mainUrl: vm && vm.links ? (vm.links.main || "") : ""

    readonly property string title: body.item ? body.item.title : ""
    readonly property string iconName: body.item ? body.item.iconName : ""

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius * 2
        readonly property color base: Kirigami.Theme.backgroundColor
        readonly property color ink: Kirigami.Theme.textColor
        color: Qt.rgba(base.r, base.g, base.b, hover.hovered && frame.mainUrl ? 0.72 : 0.55)
        border.width: frame.dropTarget ? 2 : 1
        border.color: frame.dropTarget ? Kirigami.Theme.highlightColor
                      : frame.editMode ? Qt.rgba(ink.r, ink.g, ink.b, 0.3)
                      : Qt.rgba(ink.r, ink.g, ink.b, hover.hovered ? 0.16 : 0.08)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }

    HoverHandler { id: hover }
    TapHandler {
        enabled: frame.mainUrl !== "" && !frame.editMode
        onTapped: frame.dash.open(frame.mainUrl)
        cursorShape: Qt.PointingHandCursor
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: frame.iconName
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: Kirigami.Units.iconSizes.small
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: frame.title
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                opacity: 0.9
            }
            PlasmaComponents.BusyIndicator {
                visible: frame.loading
                running: visible
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: Kirigami.Units.iconSizes.small
            }
            Kirigami.Icon {
                visible: !frame.loading && (frame.hasError || !!(frame.cardState && frame.cardState.cached))
                source: frame.hasError ? "data-warning" : "clock"
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: Kirigami.Units.iconSizes.small
                opacity: 0.7
                HoverHandler { id: stateHover }
                PlasmaComponents.ToolTip {
                    visible: stateHover.hovered
                    text: frame.hasError ? frame.cardState.error : i18n("Cached data – waiting for the server")
                }
            }
            Kirigami.Icon {
                visible: hover.hovered && frame.mainUrl !== "" && !frame.editMode && !frame.presentation
                source: "external-link"
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: Kirigami.Units.iconSizes.small
                opacity: 0.6
            }
            // card tools: created only when needed (hover / edit mode), so the desktop starts light
            Loader {
                id: tools
                // loaded on first hover and kept (toggling it with the hover made the hover flicker)
                property bool wanted: false
                readonly property bool shown: !frame.presentation && (frame.editMode || hover.hovered || frame.menuOpen)
                onShownChanged: if (shown) wanted = true
                active: wanted || frame.editMode
                visible: active
                opacity: shown ? 1 : 0
                enabled: shown
                sourceComponent: RowLayout {
                    spacing: 0
                    Kirigami.Icon {
                        visible: frame.editMode
                        source: "transform-move"
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: Kirigami.Units.iconSizes.small
                        opacity: 0.6
                    }
                    PlasmaComponents.ToolButton {
                        id: menuButton
                        icon.name: "overflow-menu"
                        display: PlasmaComponents.AbstractButton.IconOnly
                        text: i18n("Card options")
                        implicitWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing * 2
                        implicitHeight: implicitWidth
                        onClicked: {
                            const m = cardMenu.createObject(menuButton);
                            frame.menuOpen = true;
                            m.closed.connect(() => { frame.menuOpen = false; m.destroy(); });
                            m.popup(menuButton, 0, menuButton.height);
                        }
                        PlasmaComponents.ToolTip { text: menuButton.text }
                    }
                    PlasmaComponents.ToolButton {
                        visible: frame.editMode
                        icon.name: "view-hidden"
                        display: PlasmaComponents.AbstractButton.IconOnly
                        text: i18n("Hide this card")
                        implicitWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing * 2
                        implicitHeight: implicitWidth
                        onClicked: frame.dash.hideCard(frame.cardId)
                        PlasmaComponents.ToolTip { text: parent.text }
                    }
                }
            }
        }

        Loader {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: frame.bodyReady
            source: frame.view ? Qt.resolvedUrl("cards/" + frame.view) : ""
            opacity: frame.vm ? 1 : 0.0
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration } }
        }
        Binding { target: body.item; property: "vm"; value: frame.vm; when: body.status === Loader.Ready && !!frame.vm }
        Binding { target: body.item; property: "dash"; value: frame.dash; when: body.status === Loader.Ready }
    }

    Component {
        id: cardMenu
        PlasmaComponents.Menu {
            PlasmaComponents.MenuItem {
                text: i18n("Move earlier")
                icon.name: LayoutMirroring.enabled ? "go-next" : "go-previous"
                enabled: frame.dash.canMove(frame.cardId, -1)
                onTriggered: frame.dash.moveStep(frame.cardId, -1)
            }
            PlasmaComponents.MenuItem {
                text: i18n("Move later")
                icon.name: LayoutMirroring.enabled ? "go-previous" : "go-next"
                enabled: frame.dash.canMove(frame.cardId, 1)
                onTriggered: frame.dash.moveStep(frame.cardId, 1)
            }
            PlasmaComponents.MenuSeparator {}
            PlasmaComponents.MenuItem {
                text: i18n("Small")
                checkable: true
                checked: frame.dash.sizeOf(frame.cardId) === "1x1"
                onTriggered: frame.dash.setCardSize(frame.cardId, "1x1")
            }
            PlasmaComponents.MenuItem {
                text: i18n("Wide")
                checkable: true
                checked: frame.dash.sizeOf(frame.cardId) === "2x1"
                onTriggered: frame.dash.setCardSize(frame.cardId, "2x1")
            }
            PlasmaComponents.MenuItem {
                text: i18n("Tall")
                checkable: true
                checked: frame.dash.sizeOf(frame.cardId) === "1x2"
                onTriggered: frame.dash.setCardSize(frame.cardId, "1x2")
            }
            PlasmaComponents.MenuItem {
                text: i18n("Large")
                checkable: true
                checked: frame.dash.sizeOf(frame.cardId) === "2x2"
                onTriggered: frame.dash.setCardSize(frame.cardId, "2x2")
            }
            PlasmaComponents.MenuSeparator {}
            PlasmaComponents.Menu {
                title: frame.dash.paged ? i18n("Move to page") : i18n("Move to section")
                icon.name: "go-jump"
                PlasmaComponents.MenuItem {
                    text: i18n("Sales")
                    checkable: true
                    checked: frame.dash.cardGroup(frame.cardId) === "sales"
                    onTriggered: frame.dash.setCardGroup(frame.cardId, "sales")
                }
                PlasmaComponents.MenuItem {
                    text: i18n("Finance")
                    checkable: true
                    checked: frame.dash.cardGroup(frame.cardId) === "finance"
                    onTriggered: frame.dash.setCardGroup(frame.cardId, "finance")
                }
                PlasmaComponents.MenuItem {
                    text: i18n("Operations")
                    checkable: true
                    checked: frame.dash.cardGroup(frame.cardId) === "operations"
                    onTriggered: frame.dash.setCardGroup(frame.cardId, "operations")
                }
                PlasmaComponents.MenuItem {
                    text: i18n("My work")
                    checkable: true
                    checked: frame.dash.cardGroup(frame.cardId) === "productivity"
                    onTriggered: frame.dash.setCardGroup(frame.cardId, "productivity")
                }
            }
            PlasmaComponents.MenuItem {
                text: i18n("Show full screen")
                icon.name: "view-fullscreen"
                onTriggered: frame.dash.present(frame.cardId)
            }
            PlasmaComponents.MenuSeparator {}
            PlasmaComponents.MenuItem {
                text: i18n("Hide this card")
                icon.name: "view-hidden"
                onTriggered: frame.dash.hideCard(frame.cardId)
            }
            PlasmaComponents.MenuItem {
                text: frame.editMode ? i18n("Done arranging") : i18n("Arrange cards…")
                icon.name: frame.editMode ? "dialog-ok" : "transform-move"
                onTriggered: frame.dash.editMode = !frame.dash.editMode
            }
        }
    }

    // First load (nothing cached yet): skeleton placeholder
    PlasmaComponents.Label {
        anchors.centerIn: parent
        visible: !frame.vm
        text: frame.hasError ? i18n("Could not load this card") : i18n("Loading…")
        opacity: 0.6
    }
}
