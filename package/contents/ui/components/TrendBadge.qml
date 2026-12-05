import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

// Growth pill: ▲ +12.4% (green) / ▼ −3.1% (red) / "new"
Rectangle {
    id: badge
    property var ratio: 0          // number | null (null = no base to compare to)
    property string text: ""       // pre-formatted percent
    property bool small: false
    property bool invert: false    // for "lower is better" metrics

    readonly property bool isNew: ratio === null || ratio === undefined
    readonly property bool up: !isNew && ratio > 0.0005
    readonly property bool down: !isNew && ratio < -0.0005
    readonly property color tone: isNew ? Kirigami.Theme.highlightColor
        : (up !== invert) && (up || down) ? Kirigami.Theme.positiveTextColor
        : (up || down) ? Kirigami.Theme.negativeTextColor
        : Kirigami.Theme.disabledTextColor

    implicitWidth: row.implicitWidth + Kirigami.Units.smallSpacing * 3
    implicitHeight: row.implicitHeight + Kirigami.Units.smallSpacing
    radius: height / 2
    color: Qt.rgba(tone.r, tone.g, tone.b, 0.16)

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing / 2
        PlasmaComponents.Label {
            visible: !badge.isNew && (badge.up || badge.down)
            text: badge.up ? "▲" : "▼"
            color: badge.tone
            font.pixelSize: (badge.small ? Kirigami.Theme.smallFont.pixelSize : Kirigami.Theme.defaultFont.pixelSize) * 0.7
        }
        PlasmaComponents.Label {
            text: badge.isNew ? i18nc("no previous value to compare with", "new") : badge.text
            color: badge.tone
            font.pixelSize: badge.small ? Kirigami.Theme.smallFont.pixelSize : Kirigami.Theme.defaultFont.pixelSize
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }
}
