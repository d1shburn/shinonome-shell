import QtQuick
import Quickshell
import Quickshell.Widgets
import "../services"

FocusScope {
    id: root
    required property string outputName
    signal dismissRequested()
    property bool audioOptions: false
    implicitWidth: 452
    implicitHeight: Screenshot.previewPath ? 306 : audioOptions ? 194 : 132
    focus: visible
    Behavior on implicitHeight { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    onVisibleChanged: if (!visible) audioOptions = false

    function record(mode) {
        Screenshot.startRecording(outputName, mode)
        dismissRequested()
    }

    Connections {
        target: Screenshot
        function onActionCompleted(action) { root.dismissRequested() }
    }

    Keys.onPressed: event => {
        if (!Screenshot.previewPath || !(event.modifiers & Qt.ControlModifier)) return
        if (event.key === Qt.Key_C) { Screenshot.copy(); event.accepted = true }
        else if (event.key === Qt.Key_S) { Screenshot.save(); event.accepted = true }
    }

    Rectangle { anchors.fill: parent; radius: 23; color: Theme.surface }

    Row {
        x: 14; y: 14; height: 104; spacing: 8
        visible: !Screenshot.previewPath && !Screenshot.message
        CaptureChoice {
            width: 208; symbol: "screenshot"; title: "Screenshot"; subtitle: "Select an area"
            primary: true
            onTriggered: Screenshot.beginArea(root.outputName)
        }
        CaptureChoice {
            width: 208; symbol: Screenshot.recording ? "recording" : "video"
            title: Screenshot.recording ? "Stop recording" : "Record"
            subtitle: Screenshot.recording ? "Save the current recording" : "Record this display"
            onTriggered: {
                if (Screenshot.recording) {
                    Screenshot.stopRecording()
                    root.dismissRequested()
                } else root.audioOptions = !root.audioOptions
            }
        }
    }

    Row {
        x: 14; y: 132; height: 48; spacing: 8
        visible: root.audioOptions && !Screenshot.previewPath && !Screenshot.message
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        ActionButton { width: 136; symbol: "volume_muted"; title: "No audio"; onTriggered: root.record("none") }
        ActionButton { width: 136; symbol: "volume"; title: "System"; primary: true; onTriggered: root.record("system") }
        ActionButton { width: 136; symbol: "mic"; title: "Microphone"; onTriggered: root.record("microphone") }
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
        x: 14; y: 244; height: 48; spacing: 8
        visible: !!Screenshot.previewPath
        ActionButton {
            width: 205; symbol: "content_copy"; title: "Copy"; primary: true
            onTriggered: Screenshot.copy()
        }
        ActionButton {
            width: 205; symbol: "save"; title: "Save"
            onTriggered: Screenshot.save()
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

    component CaptureChoice: Rectangle {
        id: choice
        required property string symbol
        required property string title
        required property string subtitle
        property bool primary: false
        signal triggered()
        height: 104; radius: 18
        color: primary ? Theme.selection : choiceHit.hovered ? Theme.hover : Theme.low
        scale: choiceHit.pressed ? 0.98 : 1
        Behavior on color { ColorAnimation { duration: 130 } }
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        Icon {
            x: 16; y: 16
            name: choice.symbol === "recording" ? "video" : choice.symbol
            size: 25; tint: choice.primary ? Theme.primary : Theme.ink
        }
        Label { x: 16; y: 51; width: parent.width - 32; height: 22; text: choice.title; font.pixelSize: 14; font.weight: Font.DemiBold }
        Label { x: 16; y: 75; width: parent.width - 32; height: 18; text: choice.subtitle; color: Theme.muted; font.pixelSize: 10 }
        HitArea { id: choiceHit; anchors.fill: parent; visualFeedback: false; feedbackRadius: choice.radius; description: choice.title; onClicked: choice.triggered() }
    }

    component ActionButton: Rectangle {
        id: button
        required property string symbol
        required property string title
        property bool primary: false
        signal triggered()
        height: 48; radius: 15
        color: primary ? Theme.primary : hit.hovered ? Theme.hover : Theme.low
        scale: hit.pressed ? 0.975 : 1
        Behavior on color { ColorAnimation { duration: 125 } }
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: button.symbol; size: 16; tint: button.primary ? Theme.onPrimary : Theme.ink }
        Label { x: 42; width: parent.width - x - 18; height: parent.height; text: button.title; color: button.primary ? Theme.onPrimary : Theme.ink; font.weight: Font.DemiBold }
        HitArea { id: hit; anchors.fill: parent; visualFeedback: false; feedbackRadius: button.radius; description: button.title; onClicked: button.triggered() }
    }
}
