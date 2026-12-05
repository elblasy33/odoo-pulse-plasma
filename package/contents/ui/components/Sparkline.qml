import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.quickcharts as Charts

// GPU line chart over the period's buckets. `values` holds numbers for elapsed buckets and null for
// the future, so the x axis always spans the whole period (the line stops at "now").
Item {
    id: spark
    property var values: []
    property color color: Kirigami.Theme.highlightColor

    readonly property var elapsed: {
        const out = [];
        for (let i = 0; i < values.length; i++) { if (values[i] === null) break; out.push(values[i]); }
        return out;
    }
    readonly property real maxValue: Math.max(1, ...elapsed)

    // baseline
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        color: Kirigami.Theme.textColor
        opacity: 0.12
    }

    Charts.LineChart {
        anchors.fill: parent
        visible: spark.elapsed.length > 1
        interpolate: true
        lineWidth: 2
        fillOpacity: 0.22
        xRange { from: 0; to: Math.max(1, spark.values.length - 1); automatic: false }
        yRange { from: 0; to: spark.maxValue * 1.15; automatic: false }
        // x positions follow xRange (whole period), so the line naturally stops at "now"
        valueSources: Charts.ArraySource { array: spark.elapsed }
        colorSource: Charts.SingleValueSource { value: spark.color }
    }

    // "now" marker
    Rectangle {
        visible: spark.elapsed.length > 0 && spark.elapsed.length < spark.values.length
        x: parent.width * Math.max(0, spark.elapsed.length - 1) / Math.max(1, spark.values.length - 1) - width / 2
        y: parent.height - (spark.elapsed[spark.elapsed.length - 1] || 0) / (spark.maxValue * 1.15) * parent.height - height / 2
        width: Kirigami.Units.smallSpacing * 2
        height: width
        radius: width / 2
        color: spark.color
        border.color: Kirigami.Theme.backgroundColor
        border.width: 1
    }
}
