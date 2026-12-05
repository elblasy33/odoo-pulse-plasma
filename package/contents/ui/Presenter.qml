import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import "../code/cards.js" as Cards

// Full screen presentation (wall screen / meeting room): one card at a time, or a whole page,
// flipping automatically or with the keyboard. Same data as the widget, refreshed by it.
Window {
    id: win
    property var dash

    title: i18n("Odoo Pulse")
    visibility: Window.FullScreen
    color: "#0e1117"

    // "card": one card fills the screen · "page": the whole page as a grid
    property string mode: "card"
    property int index: 0                                  // card index (card mode)
    property int page: 0                                   // page index (page mode)
    property bool playing: dash.cfg.slideAuto
    property real progress: 0
    property bool controlsShown: true

    readonly property var ids: dash.slideIds
    readonly property var pages: dash.sections
    readonly property string cardId: ids.length ? ids[Math.min(index, ids.length - 1)] : ""
    readonly property int count: mode === "card" ? ids.length : pages.length
    readonly property int position: mode === "card" ? index : page
    readonly property string pageGroup: mode === "card" ? dash.cardGroup(cardId)
                                        : (pages.length ? pages[Math.min(page, pages.length - 1)].group : "")
    readonly property bool rtl: Qt.application.layoutDirection === Qt.RightToLeft

    function go(delta) {
        if (count === 0) return;
        const n = count;
        if (mode === "card") index = ((index + delta) % n + n) % n;
        else page = ((page + delta) % n + n) % n;
        restartSlide();
    }
    function setMode(m) {
        if (m === mode) return;
        if (m === "page") {
            const g = dash.cardGroup(cardId);
            page = Math.max(0, pages.findIndex(s => s.group === g));
        } else {
            const p = pages[page];
            index = p ? Math.max(0, ids.indexOf(p.ids[0])) : 0;
        }
        mode = m;
        restartSlide();
    }
    function restartSlide() {
        fade.restart();
        progressAnim.restart();
        sharpenTimer.restart();
        poke();
    }
    function poke() { controlsShown = true; hideTimer.restart(); }
    function close() { dash.presenting = false; }

    Component.onCompleted: {
        index = Math.max(0, ids.indexOf(dash.presentStart));
        restartSlide();
    }
    onClosing: dash.presenting = false

    // Scaled-up text is drawn with distance fields so it stays sharp (Plasma uses native glyphs).
    function sharpen(item) {
        if (!item) return;
        if (item.renderType !== undefined && item.renderType !== Text.QtRendering) item.renderType = Text.QtRendering;
        const kids = item.children;
        for (let i = 0; i < kids.length; i++) sharpen(kids[i]);
    }
    Timer { id: sharpenTimer; interval: 300; repeat: true; running: true
            onTriggered: { win.sharpen(stage); interval = 1500; } }

    // ── slideshow clock ──
    NumberAnimation {
        id: progressAnim
        target: win; property: "progress"
        from: 0; to: 1
        duration: Math.max(5, win.dash.cfg.slideSeconds) * 1000
        paused: !win.playing
        onFinished: if (win.playing) win.go(1)
    }
    onPlayingChanged: if (playing && !progressAnim.running) progressAnim.restart()

    Timer { id: hideTimer; interval: 3500; onTriggered: win.controlsShown = false }

    Shortcut { sequences: ["Escape", "Q"]; onActivated: win.close() }
    Shortcut { sequences: ["Right", "PgDown", "N"]; onActivated: win.go(win.rtl ? -1 : 1) }
    Shortcut { sequences: ["Left", "PgUp", "P"]; onActivated: win.go(win.rtl ? 1 : -1) }
    Shortcut { sequence: "Space"; onActivated: { win.playing = !win.playing; win.poke(); } }
    Shortcut { sequence: "G"; onActivated: win.setMode(win.mode === "card" ? "page" : "card") }
    Shortcut { sequence: "F5"; onActivated: win.dash.refresh() }

    Item {
        id: root
        anchors.fill: parent
        // dark, high-contrast palette for a wall screen
        Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
        Kirigami.Theme.inherit: false
        LayoutMirroring.enabled: win.rtl
        LayoutMirroring.childrenInherit: true

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.darker(Kirigami.Theme.backgroundColor, 1.4) }
                GradientStop { position: 1; color: Qt.darker(Kirigami.Theme.highlightColor, 4.5) }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            cursorShape: win.controlsShown ? Qt.ArrowCursor : Qt.BlankCursor
            onPositionChanged: win.poke()
        }

        // ── top bar: where we are, the time, controls ──
        RowLayout {
            id: topBar
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Kirigami.Units.gridUnit }
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                source: win.dash.groupIcon(win.pageGroup)
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: implicitWidth
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Kirigami.Heading {
                    level: 1
                    font.pixelSize: Kirigami.Units.gridUnit * 1.6
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: win.mode === "card"
                          ? win.dash.groupTitle(win.pageGroup) + "  ›  " + win.dash.cardTitle(win.cardId)
                          : win.dash.groupTitle(win.pageGroup)
                }
                PlasmaComponents.Label {
                    opacity: 0.7
                    text: {
                        win.dash.tick;
                        return [win.dash.companyName, win.dash.updatedText()].filter(Boolean).join(" · ");
                    }
                }
            }
            Kirigami.Heading {
                level: 1
                font.pixelSize: Kirigami.Units.gridUnit * 1.6
                opacity: 0.85
                text: { win.dash.tick; return Qt.formatTime(clock.now, Qt.locale().timeFormat(Locale.ShortFormat)); }
                Timer { id: clock; property date now: new Date(); interval: 10000; running: true; repeat: true
                        onTriggered: now = new Date() }
            }

            RowLayout {
                spacing: 0
                opacity: win.controlsShown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration } }
                PlasmaComponents.ToolButton {
                    icon.name: win.mode === "card" ? "view-grid" : "view-list-icons"
                    text: win.mode === "card" ? i18n("Whole page") : i18n("One card")
                    display: PlasmaComponents.AbstractButton.IconOnly
                    onClicked: win.setMode(win.mode === "card" ? "page" : "card")
                    PlasmaComponents.ToolTip { text: parent.text + " (G)" }
                }
                PlasmaComponents.ToolButton {
                    icon.name: win.rtl ? "go-next" : "go-previous"
                    text: i18n("Previous")
                    display: PlasmaComponents.AbstractButton.IconOnly
                    onClicked: win.go(-1)
                    PlasmaComponents.ToolTip { text: parent.text }
                }
                PlasmaComponents.ToolButton {
                    icon.name: win.playing ? "media-playback-pause" : "media-playback-start"
                    text: win.playing ? i18n("Pause") : i18n("Play")
                    display: PlasmaComponents.AbstractButton.IconOnly
                    onClicked: win.playing = !win.playing
                    PlasmaComponents.ToolTip { text: parent.text + " (Space)" }
                }
                PlasmaComponents.ToolButton {
                    icon.name: win.rtl ? "go-previous" : "go-next"
                    text: i18n("Next")
                    display: PlasmaComponents.AbstractButton.IconOnly
                    onClicked: win.go(1)
                    PlasmaComponents.ToolTip { text: parent.text }
                }
                PlasmaComponents.ToolButton {
                    icon.name: "view-restore"
                    text: i18n("Leave full screen")
                    display: PlasmaComponents.AbstractButton.IconOnly
                    onClicked: win.close()
                    PlasmaComponents.ToolTip { text: parent.text + " (Esc)" }
                }
            }
        }

        // ── stage: the card (or page), scaled up to the screen ──
        Item {
            id: stage
            anchors { left: parent.left; right: parent.right; top: topBar.bottom; bottom: footer.top
                      margins: Kirigami.Units.gridUnit * 1.5 }

            NumberAnimation { id: fade; target: stage; property: "opacity"; from: 0; to: 1
                              duration: Kirigami.Units.longDuration * 2; easing.type: Easing.OutCubic }

            // one card
            Item {
                visible: win.mode === "card"
                readonly property real s: Math.max(1, Math.min(stage.width / (Kirigami.Units.gridUnit * 30),
                                                               stage.height / (Kirigami.Units.gridUnit * 16)))
                width: stage.width / s
                height: stage.height / s
                scale: s
                transformOrigin: Item.TopLeft
                CardFrame {
                    anchors.fill: parent
                    presentation: true
                    dash: win.dash
                    cardId: win.cardId
                    view: (Cards.byId(win.cardId) || {}).view || ""
                    cardState: win.dash.cards[win.cardId] || ({})
                }
            }

            // whole page
            Flickable {
                id: pageFlick
                visible: win.mode === "page"
                anchors.fill: parent
                clip: true
                readonly property real s: Math.max(1, stage.width / (Kirigami.Units.gridUnit * 60))
                contentWidth: width
                contentHeight: pageGrid.implicitHeight * s
                BentoGrid {
                    id: pageGrid
                    width: pageFlick.width / pageFlick.s
                    height: implicitHeight
                    scale: pageFlick.s
                    transformOrigin: Item.TopLeft
                    dash: win.dash
                    presentation: true
                    cellHeight: Kirigami.Units.gridUnit * 12
                    ids: win.mode === "page" && win.pages.length ? win.pages[Math.min(win.page, win.pages.length - 1)].ids : []
                }
            }
        }

        // ── footer: position dots and the slideshow progress ──
        ColumnLayout {
            id: footer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Kirigami.Units.gridUnit }
            spacing: Kirigami.Units.smallSpacing
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: Kirigami.Units.smallSpacing * 1.5
                Repeater {
                    model: win.count
                    delegate: Rectangle {
                        required property int index
                        width: index === win.position ? Kirigami.Units.gridUnit * 1.2 : Kirigami.Units.smallSpacing * 1.6
                        height: Kirigami.Units.smallSpacing * 1.6
                        radius: height / 2
                        color: Kirigami.Theme.textColor
                        opacity: index === win.position ? 0.9 : 0.3
                        Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration } }
                        TapHandler { onTapped: { if (win.mode === "card") win.index = index; else win.page = index; win.restartSlide(); } }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 2
                color: Qt.rgba(1, 1, 1, 0.08)
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: parent.width * win.progress
                    color: Kirigami.Theme.highlightColor
                    visible: win.playing
                }
            }
        }
    }
}
