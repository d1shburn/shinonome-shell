pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../services"

Rectangle {
    id: panel
    implicitWidth: 464
    implicitHeight: content.height + 34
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
            spacing: 12
            Row {
                id: cards
                width: parent.width
                spacing: 8
                readonly property real cardWidth: (width - spacing * 2) / 3
                Metric {
                    title: "CPU temp"; symbol: "thermo"; metric: "temperature"; unit: "°C"
                    accent: Theme.palette.tertiary || (Theme.lightMode ? "#8d4666" : "#edafcb")
                }
                Metric {
                    title: "CPU usage"; symbol: "cpu"; metric: "cpu"; unit: "%"
                    accent: Theme.primary
                }
                Metric {
                    title: "Memory"; symbol: "ram"; metric: "ram"; unit: "%"
                    accent: Theme.palette.secondary || (Theme.lightMode ? "#526079" : "#b7c8e5")
                }
            }
            Item {
                width: parent.width; height: 15
                ResourceLabel { x: 12; height: parent.height; text: "−120 s"; color: Theme.muted; font.pixelSize: 11 }
                ResourceLabel {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    height: parent.height; text: "Now"; color: Theme.muted; font.pixelSize: 11
                }
            }
        }
    }

    component ResourceLabel: Label {
        renderType: Text.QtRendering
        font.hintingPreference: Font.PreferNoHinting
    }

    component Metric: Rectangle {
        id: graph
        required property string title
        required property string symbol
        required property string metric
        required property string unit
        required property color accent
        readonly property real multiplier: unit === "%" ? 100 : 1
        readonly property var samples: SystemState.history
        readonly property var reading: SystemState.readings[metric]
        readonly property string value: reading == null ? "–" : Math.round(reading * multiplier) + unit
        property real fraction: reading == null ? 0 : Math.max(0, Math.min(1, reading * multiplier / 100))
        width: cards.cardWidth; height: 182; radius: 19
        color: Theme.low
        Accessible.role: Accessible.Indicator
        Accessible.name: title + ": " + (reading == null ? "No reading" : value)
        Behavior on fraction { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }

        Shape {
            id: ring
            anchors.horizontalCenter: parent.horizontalCenter
            y: 9; width: 108; height: width
            readonly property real arcRadius: width / 2 - 6
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 5
                strokeColor: Theme.mix(Theme.raised, graph.accent, 0.19)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2; centerY: ring.height / 2
                    radiusX: ring.arcRadius; radiusY: ring.arcRadius
                    startAngle: 125; sweepAngle: 290
                }
            }
            ShapePath {
                strokeWidth: 5
                strokeColor: graph.fraction > 0 ? graph.accent : "transparent"
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2; centerY: ring.height / 2
                    radiusX: ring.arcRadius; radiusY: ring.arcRadius
                    startAngle: 125; sweepAngle: 290 * graph.fraction
                }
            }
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 22; name: graph.symbol; size: 17; tint: graph.accent
            }
            ResourceLabel {
                y: 40; width: parent.width; height: 30
                horizontalAlignment: Text.AlignHCenter
                text: graph.value; font.pixelSize: 23; font.weight: Font.DemiBold
            }
        }
        ResourceLabel {
            y: 101; width: parent.width; height: 23
            horizontalAlignment: Text.AlignHCenter
            text: graph.title; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.muted
        }
        Item {
            id: plot
            x: 12; y: 133; width: parent.width - 24; height: 36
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
                model: [1, (plot.height - 1) / 2, plot.height - 1]
                Rectangle {
                    required property real modelData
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
                        fillColor: Qt.rgba(graph.accent.r, graph.accent.g, graph.accent.b, 0.14)
                        PathPolyline {
                            path: [Qt.point(trace.modelData[0].x, plot.height), ...trace.modelData,
                                Qt.point(trace.modelData[trace.modelData.length - 1].x, plot.height)]
                        }
                    }
                    ShapePath {
                        strokeColor: graph.accent
                        strokeWidth: 1.7
                        joinStyle: ShapePath.RoundJoin
                        fillColor: "transparent"
                        PathPolyline { path: trace.modelData }
                    }
                    Rectangle {
                        visible: trace.modelData.length === 1
                        x: trace.modelData[0].x - 1.5; y: trace.modelData[0].y - 1.5
                        width: 3; height: width; radius: width / 2; color: graph.accent
                    }
                }
            }
        }
    }
}
