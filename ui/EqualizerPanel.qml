pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import "../services"

Rectangle {
    id: panel
    implicitHeight: 215
    radius: 17
    color: Theme.low

    function decibels(value) {
        return (value > 0 ? "+" : "") + value.toFixed(1).replace(/\.0$/, "")
    }

    component Action: Surface {
        id: action
        required property string title
        property bool selected: false
        signal triggered
        implicitHeight: 29
        width: caption.implicitWidth + 20
        radius: 9
        color: selected ? Theme.primary : Theme.raised
        opacity: enabled ? 1 : 0.45
        Label {
            id: caption
            anchors.centerIn: parent
            text: action.title
            font.pixelSize: 11
            color: action.selected ? Theme.onPrimary : Theme.ink
        }
        HitArea {
            anchors.fill: parent
            feedbackRadius: action.radius
            feedbackColor: caption.color
            description: action.title
            onClicked: action.triggered()
        }
    }

    Row {
        id: toolbar
        x: 12; y: 11; spacing: 6
        enabled: Equalizer.ready
        Action {
            title: Equalizer.settings.enabled ? "Enabled" : "Bypass"
            selected: Equalizer.active
            onTriggered: Equalizer.change({enabled: !Equalizer.settings.enabled})
        }
        Basic.ComboBox {
            id: presets
            width: 134; height: 29
            model: Equalizer.presetNames
            currentIndex: Equalizer.presetNames.indexOf(Equalizer.settings.preset)
            onActivated: index => Equalizer.selectPreset(textAt(index))
            Accessible.name: "Equalizer preset"
            background: Surface {
                radius: 9
                color: presets.down || presets.hovered ? Theme.hover : Theme.raised
            }
            contentItem: Label {
                leftPadding: 10; rightPadding: 25
                text: presets.displayText
                font.pixelSize: 11
            }
            indicator: Icon {
                x: presets.width - width - 8
                anchors.verticalCenter: parent.verticalCenter
                name: "back"; size: 13; tint: Theme.muted
                smoothTransform: true
                rotation: presets.popup.visible ? 90 : -90
                Behavior on rotation { NumberAnimation { duration: 135 } }
            }
            delegate: Basic.ItemDelegate {
                id: entry
                required property int index
                required property string modelData
                width: presets.width - 8; height: 30
                highlighted: index === presets.highlightedIndex
                contentItem: Label {
                    leftPadding: 6
                    text: entry.modelData; font.pixelSize: 11
                    color: entry.index === presets.currentIndex ? Theme.primary : Theme.ink
                }
                background: Rectangle {
                    radius: 7
                    color: entry.highlighted || entry.hovered ? Theme.hover : "transparent"
                }
            }
            popup: Basic.Popup {
                y: presets.height + 4
                width: presets.width
                padding: 4
                implicitHeight: Math.min(248, list.contentHeight + 8)
                background: Rectangle { radius: 11; color: Theme.raised; border.color: Theme.hover }
                contentItem: ListView {
                    id: list
                    clip: true
                    implicitHeight: contentHeight
                    model: presets.delegateModel
                    currentIndex: presets.highlightedIndex
                    boundsBehavior: Flickable.StopAtBounds
                    Basic.ScrollIndicator.vertical: Basic.ScrollIndicator {}
                }
            }
        }
        Action { title: "Reset"; onTriggered: Equalizer.selectPreset("Flat") }
        Action {
            title: "Save Custom"
            enabled: Equalizer.customDirty || Equalizer.settings.preset !== "Custom"
            onTriggered: Equalizer.saveCustom()
        }
    }

    Label {
        x: toolbar.x + toolbar.width + 8
        y: toolbar.y
        width: panel.width - x - 12; height: toolbar.height
        horizontalAlignment: Text.AlignRight
        color: Theme.muted
        font.pixelSize: 10
        text: Equalizer.headroom > 0 ? "Headroom " + panel.decibels(-Equalizer.headroom) + " dB" : "dB"
        visible: Equalizer.ready && !Equalizer.audioError && !Equalizer.storageError
    }

    Item {
        id: faderBank
        x: 10; y: 48; width: parent.width - 20; height: 137
        enabled: Equalizer.ready
        readonly property real bandWidth: (width - preamp.width - 9) / 10
        Fader {
            id: preamp
            width: 54
            frequency: "Preamp"
            minimum: -24; maximum: 6
            gain: Equalizer.settings.preamp
            onAdjusted: value => Equalizer.change({preamp: value, preset: "Custom"})
        }
        Rectangle {
            x: preamp.width + 4; y: 19; width: 1; height: 92; color: Theme.hover
        }
        Row {
            id: bands
            x: preamp.width + 9
            Repeater {
                model: Equalizer.frequencies
                Fader {
                    required property int index
                    required property int modelData
                    width: faderBank.bandWidth
                    frequency: modelData >= 1000 ? modelData / 1000 + "k" : String(modelData)
                    gain: Equalizer.settings.bands[index] ?? 0
                    onAdjusted: value => Equalizer.adjustBand(index, value)
                }
            }
        }
    }

    Label {
        x: 12; y: 188; width: parent.width - 24; height: 17
        font.pixelSize: 10; color: Theme.muted
        text: Equalizer.storageError ? "Could not save equalizer settings"
            : Equalizer.audioError ? "PipeWire equalizer unavailable"
            : !Equalizer.ready ? "Loading equalizer"
            : Equalizer.settings.enabled && !Equalizer.active ? "Starting audio processing"
            : Equalizer.active ? "Processing follows the default output" : "Audio processing is bypassed"
    }

    component Fader: Item {
        id: fader
        required property string frequency
        required property real gain
        property real minimum: -12
        property real maximum: 12
        signal adjusted(real value)
        height: faderBank.height
        Label {
            width: parent.width; height: 18
            horizontalAlignment: Text.AlignHCenter
            text: panel.decibels(slider.value)
            color: slider.value === 0 ? Theme.muted : Theme.primary
            font.pixelSize: 11
        }
        Basic.Slider {
            id: slider
            y: 20; width: parent.width; height: 94
            orientation: Qt.Vertical
            from: fader.minimum; to: fader.maximum
            stepSize: 0.5
            snapMode: Basic.Slider.SnapAlways
            value: fader.gain
            Accessible.name: fader.frequency === "Preamp" ? "Preamp" : fader.frequency + " Hz"
            Accessible.description: "Gain in decibels"
            onMoved: fader.adjusted(value)
            background: Item {
                width: 4; height: slider.height - 8
                x: (slider.width - width) / 2; y: 4
                property real zero: height * slider.to / (slider.to - slider.from)
                property real knob: height * slider.visualPosition
                Rectangle { anchors.fill: parent; radius: 2; color: Theme.raised }
                Rectangle {
                    y: Math.min(parent.zero, parent.knob); width: parent.width
                    height: Math.abs(parent.zero - parent.knob)
                    radius: 2; color: Theme.primary
                }
                Rectangle {
                    x: -2; y: parent.zero; width: 8; height: 1
                    color: Theme.muted; opacity: 0.55
                }
            }
            handle: Rectangle {
                x: (slider.width - width) / 2
                y: slider.visualPosition * (slider.height - height)
                width: slider.pressed ? 23 : 19; height: 8; radius: 4
                color: slider.hovered || slider.activeFocus || slider.value !== 0 ? Theme.primary : Theme.ink
                Behavior on width { NumberAnimation { duration: 115; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 115 } }
            }
        }
        Label {
            y: 116; width: parent.width; height: 17
            horizontalAlignment: Text.AlignHCenter
            text: fader.frequency
            color: Theme.muted; font.pixelSize: 10
        }
    }
}
