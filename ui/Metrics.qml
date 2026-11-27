pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../services"

Surface {
    id: root
    property bool compact: false
    property bool valuesVisible: true
    signal activated()
    implicitWidth: gauges.implicitWidth + (compact ? 10 : 17)
    width: implicitWidth
    color: Theme.low
    HitArea {
        anchors.fill: parent
        description: "System resources"
        feedbackColor: Theme.hover
        hoverOpacity: 0.53
        pressOpacity: 0.78
        onClicked: root.activated()
    }

    component Gauge: Item {
        id: gauge
        required property string symbol
        required property string unit
        required property string title
        required property color accent
        required property var reading
        property real fraction: reading == null ? 0 : Math.max(0, Math.min(1, symbol === "thermo" ? reading / 100 : reading))
        readonly property string value: reading == null ? "–" : Math.round(symbol === "thermo" ? reading : reading * 100) + unit
        width: dial.width + (root.valuesVisible ? valueText.width + 4 : 0)
        height: root.height
        Accessible.role: Accessible.Indicator
        Accessible.name: title + " " + value
        Behavior on fraction { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
        Item {
            id: dial
            width: root.compact ? 22 : 26; height: width
            anchors.verticalCenter: parent.verticalCenter
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 1.85
                    strokeColor: Theme.hover
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: dial.width/2; centerY: dial.height/2
                        radiusX: centerX - 1.65; radiusY: radiusX
                        startAngle: -90; sweepAngle: 360
                    }
                }
                ShapePath {
                    strokeWidth: 1.85
                    strokeColor: gauge.fraction > 0 ? gauge.accent : "transparent"
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: dial.width/2; centerY: dial.height/2
                        radiusX: centerX - 1.65; radiusY: radiusX
                        startAngle: -90; sweepAngle: 360 * gauge.fraction
                    }
                }
            }
            Icon { anchors.centerIn: parent; name: gauge.symbol; tint: gauge.accent; size: root.compact ? 12 : 14 }
        }
        Label {
            id: valueText
            anchors.left: dial.right; anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            // Reserve digit cells so CPU activity cannot move neighbouring controls.
            width: Math.ceil((gauge.symbol === "thermo" ? 5 : 4) * font.pixelSize * .61)
            visible: root.valuesVisible
            font.pixelSize: root.compact ? 11 : 12
            text: gauge.value
        }
    }
    Row {
        id: gauges
        anchors.centerIn: parent
        spacing: root.compact ? 3 : 7
        Gauge { title: "CPU temperature"; symbol: "thermo"; unit: "°C"; accent: Theme.primary; reading: SystemState.readings.temperature }
        Gauge { title: "CPU utilization"; symbol: "cpu"; unit: "%"; accent: Theme.primary; reading: SystemState.readings.cpu }
        Gauge { title: "RAM usage"; symbol: "ram"; unit: "%"; accent: Theme.primary; reading: SystemState.readings.ram }
    }
}
