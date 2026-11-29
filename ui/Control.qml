pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"

Item {
    id: root
    required property string icon
    property url iconSource: ""
    required property string description
    property string label: ""
    property color tint: Theme.ink
    property color labelColor: Theme.ink
    property color background: "transparent"
    property bool actionable: true
    property bool handlesWheel: false
    property int padding: 7
    property int iconSize: 18
    property color feedbackColor: Theme.hover
    property int labelSlots: 0
    signal clicked()
    signal scrolled(int direction)
    implicitWidth: content.implicitWidth + 2 * padding
    width: implicitWidth
    height: Theme.controlHeight
    Surface {
        anchors.fill: parent
        visible: root.background.a > 0
        color: root.background
    }
    HitArea {
        anchors.fill: parent
        enabled: root.actionable
        description: root.description
        feedbackColor: root.feedbackColor
        hoverOpacity: 0.53
        pressOpacity: 0.78
        feedbackRadius: Math.min(13, root.height / 2)
        handlesWheel: root.handlesWheel
        onClicked: root.clicked()
        onScrolled: direction => root.scrolled(direction)
    }
    Row {
        id: content
        anchors.centerIn: parent
        spacing: 5
        Icon {
            name: root.icon; size: root.iconSize
            visible: root.icon.length > 0 && !root.iconSource.toString()
            anchors.verticalCenter: parent.verticalCenter
            tint: root.tint
        }
        Loader {
            active: !!root.iconSource.toString()
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Image {
                width: root.iconSize; height: root.iconSize
                sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
                source: root.iconSource
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: root.tint }
            }
        }
        Label {
            visible: root.label.length > 0
            text: root.label; color: root.labelColor
            width: root.labelSlots ? Math.ceil(font.pixelSize * 0.61 * root.labelSlots) : implicitWidth
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
