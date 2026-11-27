pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../services"

Rectangle {
    id: panel
    implicitWidth: 464
    implicitHeight: 466
    color: Theme.surface
    radius: 25

    Flickable {
        anchors.fill: parent
        anchors.margins: 17
        contentWidth: width
        contentHeight: content.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: content
            width: parent.width
            spacing: 10
            Label {
                width: parent.width; height: 30
                text: "System resources"; font.pixelSize: 21; font.weight: Font.DemiBold
            }
            Graph { title: "CPU temperature"; symbol: "thermo"; metric: "temperature"; unit: "°C" }
            Graph { title: "CPU utilization"; symbol: "cpu"; metric: "cpu"; unit: "%" }
            Graph { title: "Memory usage"; symbol: "ram"; metric: "ram"; unit: "%" }

        }
    }

    component Graph: Rectangle {
        id: graph
        required property string title
        required property string symbol
        required property string metric
        required property string unit
        readonly property real multiplier: unit === "%" ? 100 : 1
        readonly property var samples: SystemState.history
        readonly property var reading: SystemState.readings[metric]
        width: parent.width; height: 124; radius: 17
        color: Theme.low
        Icon { x: 12; y: 13; name: graph.symbol; size: 18; tint: Theme.primary }
        Label {
            x: 39; y: 9; height: 26
            text: graph.title; font.weight: Font.DemiBold
        }
        Label {
            anchors.right: parent.right; anchors.rightMargin: 13
            y: 9; height: 26; color: Theme.primary; font.pixelSize: 17; font.weight: Font.DemiBold
            text: graph.reading == null ? "—" : Math.round(graph.reading * graph.multiplier) + graph.unit
        }
        Item {
            id: plot
            x: 13; y: 44; width: parent.width - 26; height: 50
            readonly property var groups: {
                const series = []
                let points = []
                for (let i = 0; i < graph.samples.length; i++) {
                    const sample = graph.samples[i][graph.metric]
                    if (sample == null) {
                        if (points.length) series.push(points)
                        points = []
                    } else {
                        const x = width - (graph.samples.length - 1 - i) * (width - 2) / 60 - 1
                        const value = Math.max(0, Math.min(100, sample * graph.multiplier))
                        points.push(Qt.point(x, 2 + (height - 4) * (1 - value / 100)))
                    }
                }
                if (points.length) series.push(points)
                return series
            }
            Repeater {
                model: [1, 25, 49]
                Rectangle {
                    required property int modelData
                    y: modelData; width: plot.width; height: 1
                    color: Theme.raised
                }
            }
            Repeater {
                model: plot.groups
                Shape {
                    id: trace
                    required property var modelData
                    width: plot.width; height: plot.height
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12)
                        PathPolyline {
                            path: [Qt.point(trace.modelData[0].x, plot.height), ...trace.modelData,
                                Qt.point(trace.modelData[trace.modelData.length - 1].x, plot.height)]
                        }
                    }
                    ShapePath {
                        strokeColor: Theme.primary
                        strokeWidth: 1.7
                        joinStyle: ShapePath.RoundJoin
                        fillColor: "transparent"
                        PathPolyline { path: trace.modelData }
                    }
                    Rectangle {
                        visible: trace.modelData.length === 1
                        x: trace.modelData[0].x - 1.5; y: trace.modelData[0].y - 1.5
                        width: 3; height: width; radius: width / 2; color: Theme.primary
                    }
                }
            }
        }
        Label { x: 13; y: 98; height: 19; color: Theme.muted; font.pixelSize: 11; text: "−120 s" }
        Label {
            anchors.right: parent.right; anchors.rightMargin: 13
            y: 98; height: 19; color: Theme.muted; font.pixelSize: 11
            text: graph.reading == null ? "No reading" : "Now"
        }
    }
}
