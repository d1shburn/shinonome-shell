pragma ComponentBehavior: Bound
import QtQuick
import "../services"

Row {
    id: root
    property bool compact: false
    property bool micro: false
    readonly property int pad: micro ? 4 : compact ? 6 : 8
    readonly property int deviceCell: micro ? 24 : compact ? 26 : 30
    readonly property string volume: SystemState.audio ? Math.round(SystemState.audio.volume * 100) + "%" : "–"
    readonly property color audioTint: SystemState.audio && !SystemState.audio.muted ? Theme.ink : Theme.muted
    width: implicitWidth
    height: Theme.controlHeight
    spacing: micro ? 3 : 6
    readonly property real volumeWidth: volumeControl.width
    readonly property real volumeLeft: volumeControl.x
    signal devicesRequested()
    signal audioRequested()

    Control {
        icon: "keyboard"; iconSize: root.micro ? 18 : 21
        tint: Theme.muted; label: Compositor.layoutLabel; labelSlots: 2
        background: Theme.low; padding: root.pad
        description: "Switch keyboard layout: " + Compositor.layoutName
        actionable: Compositor.layouts.length > 1
        onClicked: Compositor.nextLayout()
    }
    Control {
        id: volumeControl
        icon: SystemState.volumeIcon; iconSize: root.micro ? 17 : 18
        tint: root.audioTint; labelColor: root.audioTint
        label: root.volume; labelSlots: 4
        background: Theme.low; padding: root.pad
        description: "Sound settings (" + root.volume + ")"
        handlesWheel: !!SystemState.audio
        onClicked: root.audioRequested()
        onScrolled: direction => SystemState.adjustVolume(direction * 0.05)
    }
    Surface {
        id: connected
        width: devices.implicitWidth + (root.micro ? 10 : 16)
        color: Theme.low
        HitArea {
            anchors.fill: parent
            description: "Connectivity and audio"
            feedbackRadius: connected.radius
            feedbackColor: Theme.hover
            hoverOpacity: 0.53
            pressOpacity: 0.78
            handlesWheel: !!SystemState.audio
            onClicked: root.devicesRequested()
            onScrolled: direction => SystemState.adjustVolume(direction * 0.05)
        }
        Row {
            id: devices
            anchors.centerIn: parent
            Item {
                width: root.deviceCell; height: Theme.controlHeight
                Icon {
                    name: "wifi"; size: root.micro ? 19 : 21
                    anchors.centerIn: parent
                    tint: SystemState.wifiConnected ? Theme.primary : Theme.muted
                }
            }
            Item {
                width: root.deviceCell; height: Theme.controlHeight
                Icon {
                    name: SystemState.btConnected ? "bluetooth_connected" : "bluetooth"; size: 18
                    anchors.centerIn: parent
                    tint: SystemState.btConnected ? Theme.primary : Theme.muted
                }
            }
            Item {
                visible: Screenshot.recording
                width: root.deviceCell; height: Theme.controlHeight
                Icon {
                    anchors.centerIn: parent
                    name: "videocam"; size: root.micro ? 18 : 20
                    materialFamily: Theme.captureIconFamily
                    tint: Theme.primary
                    SequentialAnimation on opacity {
                        running: Screenshot.recording; loops: Animation.Infinite
                        NumberAnimation { to: 0.62; duration: 650; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
    }
}
