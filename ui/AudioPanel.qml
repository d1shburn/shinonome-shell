pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import Quickshell.Services.Pipewire
import "../services"

Rectangle {
    id: panel
    required property bool opened
    implicitWidth: 448
    implicitHeight: Math.min(585, content.implicitHeight + 34)
    radius: 25
    color: Theme.surface
    property string selecting: ""
    onOpenedChanged: {
        DeskControls.audioPageVisible = opened
        if (!opened) selecting = ""
    }
    Component.onDestruction: if (opened) DeskControls.audioPageVisible = false
    readonly property var audioStreams: opened ? Pipewire.nodes.values.filter(node => node.isStream && (node.type & PwNodeType.Audio) !== 0 && !Equalizer.isFilterNode(node)) : []
    // PipeWire media direction is relative to the application, not to the mixer.
    readonly property var streams: audioStreams.filter(node => node.properties?.["media.class"] === "Stream/Output/Audio")
    PwObjectTracker {
        objects: panel.opened ? panel.audioStreams : []
    }

    function nameOf(node) {
        return node?.properties?.["application.name"] || node?.description || node?.nickname || node?.name || "Unavailable"
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 17
        contentWidth: width
        contentHeight: content.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
        Column {
            id: content
            width: parent.width
            spacing: 10
            Label {
                width: parent.width; height: 30
                text: "Sound"; font.pixelSize: 21; font.weight: Font.DemiBold
            }
            DeviceGroup {
                title: "Output"; symbol: "volume"; node: DeskControls.sink
                devices: DeskControls.outputs
            }
            DeviceGroup {
                title: "Input"; symbol: "mic"; node: DeskControls.source
                devices: DeskControls.inputs; input: true
            }
            Label {
                width: parent.width; height: 27; text: "Applications"
                font.pixelSize: 16; font.weight: Font.DemiBold
            }
            Label {
                width: parent.width; height: 28; visible: !panel.streams.length
                text: "No active playback streams"; color: Theme.muted
            }
            Repeater {
                model: panel.opened ? panel.streams : []
                Level {
                    required property var modelData
                    node: modelData; title: panel.nameOf(node); symbol: "volume"
                }
            }
        }
    }

    component DeviceGroup: Column {
        id: group
        required property string title
        required property string symbol
        required property var node
        required property var devices
        property bool input: false
        readonly property bool expanded: panel.selecting === title
        width: parent.width
        spacing: 3
        Rectangle {
            width: parent.width; height: 45; radius: 13; color: Theme.low
            Label {
                x: 12; width: 70; height: parent.height
                text: group.title; font.weight: Font.DemiBold
            }
            Label {
                x: 85; width: parent.width - x - 42; height: parent.height
                text: panel.nameOf(group.node); color: Theme.muted
            }
            Icon {
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                name: "back"; size: 16; tint: Theme.muted; smoothTransform: true
                rotation: group.expanded ? 90 : -90
                Behavior on rotation { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
            }
            HitArea {
                anchors.fill: parent
                description: "Choose " + group.title.toLowerCase() + " device"
                enabled: group.devices.length > 0
                onClicked: panel.selecting = group.expanded ? "" : group.title
            }
        }
        Item {
            width: parent.width; height: group.expanded ? choices.implicitHeight : 0
            clip: true
            enabled: group.expanded
            Behavior on height { NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
            Column {
                id: choices
                width: parent.width; spacing: 3
                Repeater {
                    model: group.devices
                    Rectangle {
                        id: device
                        required property var modelData
                        readonly property bool selected: modelData === group.node
                        width: choices.width; height: 35; radius: 10
                        color: selected ? Theme.selection : Theme.low
                        Behavior on color { ColorAnimation { duration: 130 } }
                        Label {
                            x: 12; width: parent.width - 47; height: parent.height
                            text: panel.nameOf(device.modelData)
                        }
                        Icon {
                            anchors.right: parent.right; anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            name: "check"; tint: Theme.primary; visible: device.selected
                        }
                        HitArea {
                            anchors.fill: parent
                            description: panel.nameOf(device.modelData)
                            onClicked: {
                                DeskControls.selectAudio(device.modelData, group.input)
                                panel.selecting = ""
                            }
                        }
                    }
                }
            }
        }
        Level { node: group.node; title: group.title + " volume"; symbol: group.symbol; showTitle: false }
    }

    component Level: Rectangle {
        id: level
        required property var node
        required property string title
        required property string symbol
        property bool showTitle: true
        readonly property var audio: node?.audio ?? null
        readonly property bool muted: audio?.muted ?? false
        width: parent.width; height: showTitle ? 58 : 38; radius: 13; color: Theme.low
        HitArea {
            x: 6; anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32; circle: 30
            enabled: !!level.audio
            description: (level.muted ? "Unmute " : "Mute ") + level.title
            onClicked: if (level.audio) level.audio.muted = !level.muted
            Icon {
                anchors.centerIn: parent; size: 18
                name: level.muted ? (level.symbol === "mic" ? "mic_off" : "volume_muted") : level.symbol
                tint: level.muted ? Theme.muted : Theme.primary
            }
        }
        Label {
            x: 47; y: 5; width: parent.width - x - 62; height: 22
            visible: level.showTitle; text: level.title
        }
        Label {
            anchors.right: parent.right; anchors.rightMargin: 11
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.muted
            text: level.audio ? Math.round((slider.pressed ? slider.value : level.audio.volume) * 100) + "%" : "—"
        }
        Basic.Slider {
            id: slider
            x: 47; y: level.showTitle ? 29 : 6; width: parent.width - x - 55; height: 26
            enabled: !!level.audio
            from: 0; to: 1
            Binding on value {
                when: !slider.pressed
                restoreMode: Binding.RestoreNone
                value: Math.min(1, level.audio?.volume ?? 0)
            }
            Accessible.name: level.title
            onMoved: DeskControls.setVolume(level.audio, value)
            background: Rectangle {
                width: slider.width; height: 6; y: (slider.height - height) / 2
                radius: 3; color: Theme.raised
                Rectangle {
                    width: Math.max(0, slider.handle.x - 3); height: parent.height
                    radius: Math.min(width, height) / 2
                    color: level.muted ? Theme.muted : Theme.primary
                    visible: slider.enabled
                }
            }
            handle: Rectangle {
                x: slider.visualPosition * (slider.width - width); y: (slider.height - height) / 2
                width: 5; height: slider.pressed ? 20 : 16; radius: 2.5
                visible: slider.enabled
                color: level.muted ? Theme.muted : Theme.primary
                Behavior on height { NumberAnimation { duration: 110 } }
            }
        }
    }
}
