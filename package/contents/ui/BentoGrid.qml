import QtQuick
import org.kde.kirigami as Kirigami
import "../code/cards.js" as Cards

// Responsive Bento grid: column count follows the width, each card asks for a span (w×h cells)
// and is placed first-fit; positions animate when the widget is resized or cards change.
Item {
    id: grid
    property var dash
    property var ids: []
    property bool presentation: false      // full screen: no editing, no hover tools

    property real minCellWidth: Kirigami.Units.gridUnit * 11
    property real cellHeight: Kirigami.Units.gridUnit * 9
    property real spacing: Kirigami.Units.largeSpacing

    readonly property int columns: Math.max(1, Math.floor((width + spacing) / (minCellWidth + spacing)))
    readonly property real cellWidth: (width - (columns - 1) * spacing) / columns
    // sizes are part of the inputs so a resize from the card menu re-flows the grid
    readonly property var placement: computePlacement(ids, columns, dash ? dash.cfg.cardSizes : [])

    // drag and drop (edit mode): the card being dragged and the card it would land on
    property string dragId: ""
    property string dropId: ""

    implicitHeight: placement.rows > 0 ? placement.rows * cellHeight + (placement.rows - 1) * spacing : 0

    function computePlacement(ids, cols, sizes) {
        const used = [];   // used[row][col]
        const out = {};
        let rows = 0;
        const free = (r, c, w, h) => {
            for (let y = r; y < r + h; y++)
                for (let x = c; x < c + w; x++)
                    if (used[y] && used[y][x]) return false;
            return true;
        };
        ids.forEach(id => {
            const span = Cards.spanFor(id, sizes);
            let w = Math.min(span.w, cols);
            const h = span.h || 1;
            for (let r = 0; ; r++) {
                let placed = false;
                for (let c = 0; c + w <= cols; c++) {
                    if (free(r, c, w, h)) {
                        for (let y = r; y < r + h; y++) {
                            used[y] = used[y] || [];
                            for (let x = c; x < c + w; x++) used[y][x] = true;
                        }
                        out[id] = { col: c, row: r, w: w, h: h };
                        rows = Math.max(rows, r + h);
                        placed = true;
                        break;
                    }
                }
                if (placed) break;
            }
        });
        // stretch a lonely card on the last row to the full width (no ragged holes)
        ids.forEach(id => {
            const p = out[id];
            if (!p) return;
            const rowMates = ids.filter(o => out[o] && out[o].row === p.row);
            if (rowMates.length === 1 && p.h === 1) { p.col = 0; p.w = cols; }
        });
        return { cells: out, rows: rows };
    }

    // card under a point in grid (visual) coordinates; the dragged card itself is skipped
    function cardAt(px, py) {
        for (let i = 0; i < cards.count; i++) {
            const it = cards.itemAt(i);
            if (it && it.cardId !== dragId && px >= it.x && px < it.x + it.width && py >= it.y && py < it.y + it.height)
                return it.cardId;
        }
        return "";
    }

    Repeater {
        id: cards
        model: grid.ids
        delegate: CardFrame {
            id: frame
            required property string modelData
            readonly property bool dragging: grid.dragId === modelData
            editMode: grid.dash && !grid.presentation ? grid.dash.editMode : false
            presentation: grid.presentation
            dropTarget: grid.dropId === modelData
            z: dragging ? 10 : 0
            opacity: dragging ? 0.85 : 1
            transform: Translate { x: frame.dragging ? drag.translation.x : 0; y: frame.dragging ? drag.translation.y : 0 }

            DragHandler {
                id: drag
                target: null
                enabled: frame.editMode
                cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onActiveChanged: {
                    if (active) {
                        grid.dragId = frame.modelData;
                    } else {
                        if (grid.dropId) grid.dash.dropCard(frame.modelData, grid.dropId);
                        grid.dragId = "";
                        grid.dropId = "";
                    }
                }
                onTranslationChanged: if (active)
                    grid.dropId = grid.cardAt(frame.x + frame.width / 2 + translation.x,
                                              frame.y + frame.height / 2 + translation.y)
            }
            readonly property var cell: grid.placement.cells[modelData] || { col: 0, row: 0, w: 1, h: 1 }
            dash: grid.dash
            cardId: modelData
            view: (Cards.byId(modelData) || {}).view || ""
            cardState: grid.dash.cards[modelData] || ({})
            // explicit x is not mirrored by Qt: mirror it ourselves for right-to-left languages
            readonly property real logicalX: cell.col * (grid.cellWidth + grid.spacing)
            x: grid.LayoutMirroring.enabled ? grid.width - logicalX - width : logicalX
            y: cell.row * (grid.cellHeight + grid.spacing)
            width: cell.w * grid.cellWidth + (cell.w - 1) * grid.spacing
            height: cell.h * grid.cellHeight + (cell.h - 1) * grid.spacing
            Behavior on x { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
        }
    }
}
