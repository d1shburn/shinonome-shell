import QtQuick
import QtQuick.Controls.Basic as Basic
import Quickshell.Widgets
import "../services"

FocusScope {
    id: root
    required property string outputName
    required property bool opened
    signal dismissRequested()
    property bool audioOptions: false
    implicitWidth: 452
    implicitHeight: Screenshot.previewPath ? 306 : Screenshot.message ? 100 : audioOptions ? 252 : 176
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
                symbol: Screenshot.recording ? "recording" : "video"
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
        x: 14; y: 14; width: parent.width - 28; height: 218; radius: 17
        visible: !!Screenshot.previewPath
        color: Theme.low
        ClippingRectangle {
            anchors.fill: parent; anchors.margins: 4; radius: 14
            color: Theme.low
            Image {
                anchors.fill: parent
                source: Screenshot.previewPath ? "file://" + Screenshot.previewPath : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true; cache: false
            }
        }
    }

    Row {
        id: actions
        x: 14; y: 244; width: parent.width - 28; height: 48; spacing: 8
        visible: !!Screenshot.previewPath
        ActionButton {
            id: copyButton
            width: (actions.width - actions.spacing) / 2
            symbol: "content_copy"; title: "Copy"; primary: true
            KeyNavigation.right: saveButton
            onClicked: Screenshot.copy()
        }
        ActionButton {
            id: saveButton
            width: copyButton.width; symbol: "save"; title: "Save"
            KeyNavigation.left: copyButton
            onClicked: Screenshot.save()
        }
    }

    Item {
        anchors.fill: parent
        visible: !Screenshot.previewPath && !!Screenshot.message
        Icon { id: stateIcon; x: 20; anchors.verticalCenter: parent.verticalCenter; name: "error"; size: 23; tint: Theme.primary }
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

    component CaptureChoice: CaptureButton {
        id: choice
        required property string subtitle
        height: 108; radius: 17
        contentItem: Item {
            Surface {
                x: 7; y: 7; width: 37; height: 37; radius: 11
                color: choice.emphasized ? Theme.selection : Theme.raised
                Icon {
                    id: glyph
                    x: (parent.width - width + glyphMetrics.advanceWidth - glyphMetrics.tightBoundingRect.width) / 2
                        - glyphMetrics.tightBoundingRect.x
                    y: parent.height / 2 - baselineOffset
                        - glyphMetrics.tightBoundingRect.y - glyphMetrics.tightBoundingRect.height / 2
                    name: choice.symbol; size: choice.symbol === "recording" ? 15 : 21
                    tint: Theme.primary
                }
                TextMetrics {
                    id: glyphMetrics
                    font: glyph.font
                    renderType: glyph.renderType
                    text: glyph.text
                }
            }
            Label {
                x: 7; y: 48; width: parent.width - 14; height: 22
                text: choice.title; font.pixelSize: 14; font.weight: Font.DemiBold
            }
            Label {
                x: 7; y: 70; width: parent.width - 14; height: 17
                text: choice.subtitle; font.pixelSize: 11; color: Theme.muted
            }
        }
    }

    component ActionButton: CaptureButton {
        id: action
        height: 48
        contentItem: Item {
            Icon {
                x: 3
                anchors.verticalCenter: parent.verticalCenter
                name: action.symbol; size: 15
                tint: action.primary ? Theme.onPrimary : Theme.ink
            }
            Label {
                x: 26; width: parent.width - x - 2; height: parent.height
                text: action.title
                font.pixelSize: 12; font.weight: Font.DemiBold
                color: action.primary ? Theme.onPrimary : Theme.ink
            }
        }
    }
}
