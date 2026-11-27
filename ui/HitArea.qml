import QtQuick
import "../services"

Item {
    id: root
    required property string description
    signal clicked()
    signal scrolled(int direction)
    property bool handlesWheel: false
    property real circle: 0
    property color feedbackColor: Theme.ink
    property real hoverOpacity: 0.075
    property real pressOpacity: hoverOpacity + 0.045
    property bool visualFeedback: true
    property real feedbackRadius: 11
    readonly property bool pressed: mouse.pressed
    readonly property bool hovered: mouse.containsMouse
    Accessible.role: Accessible.Button
    Accessible.name: description
    Accessible.onPressAction: if (enabled) clicked()

    Rectangle {
        anchors.centerIn: parent
        width: root.circle || parent.width
        height: root.circle || parent.height
        radius: root.circle ? width / 2 : Math.min(root.feedbackRadius, height / 2)
        color: root.feedbackColor
        opacity: !root.visualFeedback ? 0 : root.pressed ? root.pressOpacity : root.hovered ? root.hoverOpacity : 0
        Behavior on opacity { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
        onWheel: event => {
            event.accepted = root.handlesWheel && event.angleDelta.y !== 0
            if (event.accepted) root.scrolled(event.angleDelta.y > 0 ? 1 : -1)
        }
    }
}
