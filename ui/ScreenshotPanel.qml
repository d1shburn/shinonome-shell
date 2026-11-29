import QtQuick
import QtQuick.Controls.Basic as Basic
import Quickshell.Widgets
import "../services"

FocusScope {
    id: root
    required property string outputName
    required property bool opened
    required property real previewHeightLimit
    signal dismissRequested()
    property bool audioOptions: false
    readonly property real previewAspect: previewImage.status === Image.Ready && previewImage.implicitHeight > 0
        ? previewImage.implicitWidth / previewImage.implicitHeight : 16 / 9
    implicitWidth: Screenshot.previewPath ? Math.min(452, Math.max(128, previewHeightLimit * previewAspect + 28)) : 452
    implicitHeight: Screenshot.previewPath ? previewFrame.height + actions.height + 40
        : Screenshot.message ? 100 : audioOptions ? 252 : 176
    focus: visible
    Behavior on implicitHeight { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    onVisibleChanged: if (!visible) audioOptions = false
    onOpenedChanged: if (opened) Qt.callLater(focusChoice)

    function focusChoice() {
        if (!opened) return
        if (Screenshot.previewPath) copyButton.forceActiveFocus()
        else if (!Screenshot.message) screenshotChoice.forceActiveFocus()
    }

    function selectRecording() {
        if (Screenshot.recording) {
            Screenshot.stopRecording()
            dismissRequested()
        } else if (!Screenshot.launchingRecording) {
            audioOptions = !audioOptions
            if (audioOptions) systemAudio.forceActiveFocus()
            else recordingChoice.forceActiveFocus()
        }
    }

    function elapsed() {
        const seconds = Screenshot.recordingSeconds
        const minutes = Math.floor(seconds / 60)
        return String(minutes).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0")
    }

    function record(mode) {
        Screenshot.startRecording(outputName, mode)
        dismissRequested()
    }

    Connections {
        target: Screenshot
        function onActionCompleted(action) { root.dismissRequested() }
        function onPreviewPathChanged() { if (Screenshot.previewPath) Qt.callLater(root.focusChoice) }
    }

    Keys.onEscapePressed: {
        if (audioOptions) {
            audioOptions = false
            recordingChoice.forceActiveFocus()
        } else dismissRequested()
    }

    Keys.onPressed: event => {
        if (!Screenshot.previewPath || !(event.modifiers & Qt.ControlModifier)) return
        if (event.key === Qt.Key_C) { Screenshot.copy(); event.accepted = true }
        else if (event.key === Qt.Key_S) { Screenshot.save(); event.accepted = true }
    }

    Rectangle { anchors.fill: parent; radius: 23; color: Theme.surface }

    readonly property bool choosing: !Screenshot.previewPath && !Screenshot.message

    Item {
        anchors.fill: parent
        visible: root.choosing
        clip: true

        Label {
            x: 17; y: 11; width: parent.width - 34; height: 33
            text: "Capture"; font.pixelSize: 18; font.weight: Font.DemiBold
        }

        Row {
            id: choices
            x: 14; y: 52; width: parent.width - 28; spacing: 8
            CaptureChoice {
                id: screenshotChoice
                width: (choices.width - choices.spacing) / 2
                symbol: "screenshot"; title: "Screenshot"; subtitle: "Select an area"
                KeyNavigation.right: recordingChoice
                KeyNavigation.down: root.audioOptions ? systemAudio : null
                onClicked: {
                    root.audioOptions = false
                    Screenshot.beginArea(root.outputName)
                }
            }
            CaptureChoice {
                id: recordingChoice
                width: screenshotChoice.width
                symbol: "video"
                activeRecording: Screenshot.recording
                title: Screenshot.recording ? "Stop recording" : "Screen Recording"
                subtitle: Screenshot.recording ? root.elapsed() + " elapsed"
                    : Screenshot.launchingRecording ? "Starting…" : "Record this display"
                selected: root.audioOptions || Screenshot.recording
                enabled: !Screenshot.launchingRecording
                KeyNavigation.left: screenshotChoice
                KeyNavigation.down: root.audioOptions ? systemAudio : null
                onClicked: root.selectRecording()
            }
        }

        Item {
            x: 14; y: choices.y + choices.height + 10
            width: parent.width - 28; height: 66
            visible: opacity > 0
            enabled: root.audioOptions
            opacity: root.audioOptions ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 125 } }

            Label {
                x: 3; width: parent.width - 6; height: 18
                text: "Recording audio"; font.pixelSize: 11; color: Theme.muted
            }
            Row {
                id: audio
                y: 23; width: parent.width; spacing: 7
                readonly property real buttonWidth: (width - 2 * spacing) / 3

                ActionButton {
                    id: noAudio
                    width: audio.buttonWidth; height: 40
                    symbol: "volume_muted"; title: "No audio"
                    KeyNavigation.right: systemAudio
                    KeyNavigation.up: recordingChoice
                    onClicked: root.record("none")
                }
                ActionButton {
                    id: systemAudio
                    width: audio.buttonWidth; height: 40
                    symbol: "volume"; title: "System"
                    KeyNavigation.left: noAudio
                    KeyNavigation.right: microphone
                    KeyNavigation.up: recordingChoice
                    onClicked: root.record("system")
                }
                ActionButton {
                    id: microphone
                    width: audio.buttonWidth; height: 40
                    symbol: "mic"; title: "Microphone"
                    KeyNavigation.left: systemAudio
                    KeyNavigation.up: recordingChoice
                    onClicked: root.record("microphone")
                }
            }
        }
    }

    ClippingRectangle {
        id: previewFrame
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        width: Math.min(Math.max(1, parent.width - 28), root.previewHeightLimit * root.previewAspect)
        height: width / root.previewAspect
        radius: Math.min(17, width / 2, height / 2)
        visible: !!Screenshot.previewPath
        color: Theme.low
        Image {
            id: previewImage
            anchors.fill: parent
            source: Screenshot.previewPath ? "file://" + Screenshot.previewPath : ""
            sourceSize: Qt.size(848, 840)
            fillMode: Image.PreserveAspectFit
            asynchronous: true; cache: false
        }
    }

    Flow {
        id: actions
        readonly property bool stacked: width < 170
        x: 14; y: previewFrame.y + previewFrame.height + 12
        width: parent.width - 28; height: stacked ? 104 : 48; spacing: 8
        visible: !!Screenshot.previewPath
        ActionButton {
            id: copyButton
            width: actions.stacked ? actions.width : (actions.width - actions.spacing) / 2
            symbol: "content_copy"; title: "Copy"; primary: true
            KeyNavigation.right: saveButton
            KeyNavigation.down: actions.stacked ? saveButton : null
            onClicked: Screenshot.copy()
        }
        ActionButton {
            id: saveButton
            width: copyButton.width; symbol: "save"; title: "Save"
            KeyNavigation.left: copyButton
            KeyNavigation.up: actions.stacked ? copyButton : null
            onClicked: Screenshot.save()
        }
    }

    Item {
        anchors.fill: parent
        visible: !Screenshot.previewPath && !!Screenshot.message
        CaptureIcon { x: 20; anchors.verticalCenter: parent.verticalCenter; name: "error"; size: 23; tint: Theme.primary }
        Label {
            x: 60; width: parent.width - x - 20; height: parent.height
            text: Screenshot.message
            font.pixelSize: 16; font.weight: Font.DemiBold
        }
    }

    component CaptureButton: Basic.Button {
        id: button
        required property string title
        required property string symbol
        property real radius: 13
        property bool primary: false
        property bool selected: false
        readonly property bool emphasized: activeFocus || hovered || selected
        text: title
        focusPolicy: Qt.StrongFocus
        opacity: enabled ? 1 : 0.55
        scale: down ? 0.975 : 1
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }

        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) clicked() }
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) clicked() }

        background: Surface {
            width: button.width; height: button.height
            radius: button.radius
            color: button.primary ? Theme.primary
                : button.down || button.selected ? Theme.selection : button.emphasized ? Theme.hover : Theme.low
            border.width: button.activeFocus ? 1 : 0
            border.color: Theme.primary
        }
    }

    component CaptureIcon: Item {
        id: cell
        required property string name
        required property color tint
        property real size: 21
        width: size
        height: size
        Icon {
            id: glyph
            name: cell.name; size: cell.size; tint: cell.tint
            x: (parent.width - width + metrics.advanceWidth - metrics.tightBoundingRect.width) / 2
                - metrics.tightBoundingRect.x
            y: parent.height / 2 - baselineOffset - metrics.tightBoundingRect.y - metrics.tightBoundingRect.height / 2
        }
        TextMetrics {
            id: metrics
            font: glyph.font
            renderType: glyph.renderType
            text: glyph.text
        }
    }

    component CaptureChoice: CaptureButton {
        id: choice
        required property string subtitle
        property bool activeRecording: false
        height: 108; radius: 17
        contentItem: Item {
            Surface {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 7; width: 37; height: 37; radius: 11
                color: choice.activeRecording ? Theme.mix(Theme.raised, Theme.recordingAccent, 0.24)
                    : choice.emphasized ? Theme.selection : Theme.raised
                CaptureIcon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -1
                    name: choice.symbol; tint: Theme.primary
                    visible: !choice.activeRecording
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 15; height: width; radius: 4
                    color: Theme.recordingAccent
                    visible: choice.activeRecording
                }
            }
            Label {
                x: 7; y: 48; width: parent.width - 14; height: 22
                horizontalAlignment: Text.AlignHCenter
                text: choice.title; font.pixelSize: 14; font.weight: Font.DemiBold
            }
            Label {
                x: 7; y: 70; width: parent.width - 14; height: 17
                horizontalAlignment: Text.AlignHCenter
                text: choice.subtitle; font.pixelSize: 11; color: Theme.muted
            }
        }
    }

    component ActionButton: CaptureButton {
        id: action
        height: 48
        contentItem: Item {
            Row {
                anchors.centerIn: parent
                height: parent.height
                spacing: 6
                CaptureIcon {
                    id: actionIcon
                    anchors.verticalCenter: parent.verticalCenter
                    name: action.symbol; size: 15
                    tint: action.primary ? Theme.onPrimary : Theme.ink
                }
                Label {
                    width: Math.min(implicitWidth, Math.max(0, action.contentItem.width - actionIcon.width - parent.spacing))
                    height: parent.height
                    text: action.title
                    font.pixelSize: 12; font.weight: Font.DemiBold
                    color: action.primary ? Theme.onPrimary : Theme.ink
                }
            }
        }
    }
}
