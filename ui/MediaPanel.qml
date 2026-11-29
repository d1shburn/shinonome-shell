pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import Quickshell.Widgets
import "../services"

Rectangle {
    id: root
    required property bool opened
    implicitWidth: 540
    implicitHeight: 372 + equalizerReveal.height
    radius: 25
    color: Theme.surface
    property real position: 0
    property bool equalizerExpanded: false
    readonly property real duration: Math.max(0, Media.duration)
    readonly property real progress: duration > 0 ? Math.max(0, Math.min(1, position / duration)) : 0

    function updatePosition() { position = Math.max(0, Media.readPosition()) }
    function clock(value) {
        if (!Number.isFinite(value) || value < 0) return "0:00"
        const seconds = Math.floor(value)
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    }
    onOpenedChanged: {
        if (opened) updatePosition()
        else equalizerExpanded = false
    }
    Timer { interval: 250; repeat: true; running: root.opened && !!Media.player; onTriggered: root.updatePosition() }

    Row {
        x: 20; y: 15; height: 31; spacing: 9
        Icon { name: "music"; size: 22; tint: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
        Label { text: "Now Playing"; font.pixelSize: 20; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
    }
    Label {
        anchors.right: parent.right; anchors.rightMargin: 20; y: 16; height: 28; width: 180
        text: Media.player?.identity || "No player"
        color: Theme.muted; horizontalAlignment: Text.AlignRight
    }

    ClippingRectangle {
        id: artwork
        x: 20; y: 58; width: 178; height: 178; radius: 22
        color: Theme.low
        Image {
            id: cover
            anchors.fill: parent
            source: Media.artwork
            sourceSize: Qt.size(356, 356)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Icon { anchors.centerIn: parent; name: "music"; size: 52; tint: Theme.muted; visible: cover.status !== Image.Ready }
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 46; color: "#66000000"
            Row {
                id: spectrum
                anchors.centerIn: parent; height: 24; spacing: 3
                Repeater {
                    model: 12
                    Rectangle {
                        required property int index
                        y: (spectrum.height - height) / 2
                        width: 3; radius: 1.5
                        height: 3 + 20 * (Media.levels[index % Math.max(1, Media.levels.length)] || 0)
                        color: Theme.white
                        opacity: Media.playing ? 0.9 : 0.42
                        Behavior on height { NumberAnimation { duration: Media.playing ? 46 : 170; easing.type: Easing.OutSine } }
                    }
                }
            }
        }
    }

    Item {
        x: 218; y: 58; width: parent.width - x - 20; height: 178
        Label {
            width: parent.width; height: 31
            text: Media.title || "Nothing playing"
            font.pixelSize: 19; font.weight: Font.DemiBold
        }
        Label {
            y: 31; width: parent.width; height: 24
            text: Media.artist || "Start playback to see media here"
            color: Theme.muted; font.pixelSize: 14
            renderType: Text.QtRendering
            font.hintingPreference: Font.PreferNoHinting
        }
        Rectangle {
            y: 67; width: parent.width; height: 111; radius: 17
            color: Theme.low
            Rectangle { x: 14; y: 18; width: 3; height: parent.height - 36; radius: 1.5; color: Theme.primary }
            Marquee {
                x: 29; y: 12; width: parent.width - 43; height: parent.height - 24
                artist: Media.artist; track: Media.title; playerName: Media.player?.identity ?? ""
                active: root.opened
                lyricRows: true
                fontSize: 14
                textColor: Theme.ink
            }
        }
    }

    Item {
        x: 20; y: 255; width: parent.width - 40; height: 38
        Rectangle { x: 0; y: 8; width: parent.width; height: 6; radius: 3; color: Theme.raised }
        Rectangle {
            x: 0; y: 8; width: parent.width * root.progress; height: 6
            radius: 3; color: Theme.primary
            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.Linear } }
        }
        Rectangle {
            x: Math.max(0, Math.min(parent.width - width, parent.width * root.progress - width / 2)); y: 4
            width: 14; height: 14; radius: 7; color: Theme.primary
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.Linear } }
        }
        Label { y: 19; width: 90; height: 19; text: root.clock(root.position); color: Theme.muted; font.pixelSize: 11 }
        Label { y: 19; anchors.right: parent.right; width: 90; height: 19; text: root.clock(root.duration); color: Theme.muted; font.pixelSize: 11; horizontalAlignment: Text.AlignRight }
    }

    Row {
        id: controls
        anchors.horizontalCenter: parent.horizontalCenter; y: 307; height: 49; spacing: 13
        MediaButton { symbol: "previous"; description: "Previous track"; enabled: Media.player?.canGoPrevious ?? false; onTriggered: Media.player?.previous() }
        MediaButton { symbol: Media.playing ? "pause" : "play"; description: Media.playing ? "Pause" : "Play"; primary: true; enabled: Media.player?.canTogglePlaying ?? false; onTriggered: Media.player?.togglePlaying() }
        MediaButton { symbol: "next"; description: "Next track"; enabled: Media.player?.canGoNext ?? false; onTriggered: Media.player?.next() }
    }

    Surface {
        anchors.right: parent.right; anchors.rightMargin: 20
        y: 316; width: 112; height: 31; radius: 10
        color: root.equalizerExpanded ? Theme.selection : Theme.low
        Rectangle {
            x: 10; anchors.verticalCenter: parent.verticalCenter
            width: 5; height: 5; radius: 2.5
            color: Equalizer.active ? Theme.primary : Theme.muted
            opacity: Equalizer.active ? 1 : 0.45
            Behavior on opacity { NumberAnimation { duration: 130 } }
        }
        Label {
            x: 20; anchors.verticalCenter: parent.verticalCenter
            text: "Equalizer"; font.pixelSize: 11
        }
        Icon {
            anchors.right: parent.right; anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            name: "back"; size: 12; tint: Theme.muted; smoothTransform: true
            rotation: root.equalizerExpanded ? 90 : -90
            Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
        HitArea {
            anchors.fill: parent
            feedbackRadius: 10
            description: root.equalizerExpanded ? "Collapse equalizer" : "Expand equalizer"
            onClicked: root.equalizerExpanded = !root.equalizerExpanded
        }
    }

    Item {
        id: equalizerReveal
        x: 20; y: 363; width: root.width - 40
        height: root.equalizerExpanded ? equalizerScroll.contentHeight + 5 : 0
        opacity: root.equalizerExpanded ? 1 : 0
        visible: height > 0
        enabled: root.equalizerExpanded
        Behavior on height { NumberAnimation { duration: 230; easing.type: Easing.InOutCubic } }
        Behavior on opacity { NumberAnimation { duration: 170 } }
        Flickable {
            id: equalizerScroll
            width: parent.width
            height: Math.min(parent.height, Math.max(0, root.height - parent.y - 12))
            contentWidth: width
            contentHeight: equalizerView.status === Loader.Ready ? equalizerView.implicitHeight : 40
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Basic.ScrollIndicator.vertical: Basic.ScrollIndicator {}
            Loader {
                id: equalizerView
                width: equalizerReveal.width
                active: root.equalizerExpanded || equalizerReveal.height > 0
                source: "EqualizerPanel.qml"
            }
            Label {
                x: 12; width: parent.width - 24; height: 40
                visible: equalizerView.status === Loader.Error
                text: "Equalizer controls are unavailable"
                color: Theme.muted
            }
        }
    }

    component MediaButton: Rectangle {
        id: button
        required property string symbol
        required property string description
        property bool primary: false
        signal triggered()
        width: primary ? 56 : 47; height: primary ? 49 : 43
        anchors.verticalCenter: parent.verticalCenter
        radius: primary ? 17 : 14
        color: primary ? Theme.primary : hit.hovered ? Theme.hover : Theme.low
        opacity: enabled ? 1 : 0.38
        scale: hit.pressed ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: 125 } }
        Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
        Icon { anchors.centerIn: parent; name: button.symbol; size: button.primary ? 25 : 21; tint: button.primary ? Theme.onPrimary : Theme.ink }
        HitArea { id: hit; anchors.fill: parent; visualFeedback: false; feedbackRadius: button.radius; description: button.description; onClicked: button.triggered() }
    }
}
