import QtQuick
import "../services"

Surface {
    id: panel
    required property bool opened
    required property bool brightness
    required property int percent
    required property bool muted
    readonly property bool active: opened || opacity > 0
    height: 51
    radius: 17
    color: Theme.surface
    opacity: opened ? 1 : 0
    y: (1 - opacity) * -7
    Behavior on opacity { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }

    Rectangle {
        x: 10; anchors.verticalCenter: parent.verticalCenter
        width: 34; height: width; radius: 11
        color: Theme.raised
        Icon {
            anchors.centerIn: parent
            name: panel.brightness ? "brightness" : SystemState.volumeIcon
            tint: panel.muted ? Theme.muted : Theme.primary
            size: 20
        }
    }
    Label {
        x: 55; y: 6; height: 22
        text: panel.brightness ? "Brightness" : panel.muted ? "Muted" : "Volume"
    }
    Label {
        anchors.right: parent.right; anchors.rightMargin: 13
        y: 6; height: 22
        text: Math.max(0, panel.percent) + "%"
        color: panel.muted ? Theme.muted : Theme.primary
    }
    Rectangle {
        x: 55; y: 34; width: parent.width - x - 13
        height: 5; radius: 2.5; color: Theme.raised
        Rectangle {
            width: parent.width * Math.min(1, Math.max(0, panel.percent / 100))
            height: parent.height; radius: Math.min(width, height) / 2
            color: panel.muted ? Theme.muted : Theme.primary
            Behavior on width { NumberAnimation { duration: 125; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 125 } }
        }
    }
}
