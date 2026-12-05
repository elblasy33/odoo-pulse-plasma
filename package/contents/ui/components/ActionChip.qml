import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

// Small clickable "count + label" chip that deep-links into Odoo.
Rectangle {
    id: chip
    property string value: ""
    property string label: ""
    property string iconName: ""
    property string url: ""
    property bool warning: false
    signal activated()

    readonly property color tone: warning ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor

    implicitWidth: row.implicitWidth + Kirigami.Units.largeSpacing * 1.5
    implicitHeight: row.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: Kirigami.Units.cornerRadius
    color: Qt.rgba(tone.r, tone.g, tone.b, mouse.containsMouse && url ? 0.16 : (warning ? 0.10 : 0.06))
    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }

    RowLayout {
        id: row
        anchors.centerIn: parent
        width: Math.min(implicitWidth, chip.width - Kirigami.Units.largeSpacing)
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Icon {
            visible: chip.iconName !== ""
            source: chip.iconName
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: Kirigami.Units.iconSizes.small
            color: chip.tone
        }
        PlasmaComponents.Label {
            text: chip.value
            font.weight: Font.Bold
            font.features: { "tnum": 1 }
            color: chip.tone
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: chip.label
            elide: Text.ElideRight
            opacity: 0.85
            color: chip.tone
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: chip.url ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: { if (chip.url) Qt.openUrlExternally(chip.url); chip.activated(); }
    }
}
