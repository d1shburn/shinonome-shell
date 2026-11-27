pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../services"

Surface {
    id: root
    color: Theme.mix(Theme.mediaSurface, Theme.mediaHover, mediaHit.pressed ? 0.66 : mediaHit.hovered ? 0.45 : 0)
    radius: 13
    signal menuRequested()
    readonly property bool transportVisible: !!Media.player && width >= 128
    readonly property bool levelsVisible: transportVisible && width >= 170

    Item {
        id: cover
        x: 5; anchors.verticalCenter: parent.verticalCenter
        width: 24; height: 24
        clip: true
        Rectangle {
            anchors.fill: parent
            color: Theme.mediaHover
        }
        Image {
            id: art
            anchors.fill: parent
            source: Media.artwork
            sourceSize: Qt.size(64, 64)
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
        }
        Icon {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            name: "music"; size: 15; tint: Theme.mediaText
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: root.color
                fillRule: ShapePath.OddEvenFill
                PathSvg { path: "M0 0h24v24H0z M7 0h10q7 0 7 7v10q0 7-7 7H7q-7 0-7-7V7q0-7 7-7z" }
            }
        }
    }
    Row {
        id: meter
        x: cover.x + cover.width + 7
        anchors.verticalCenter: parent.verticalCenter
        height: 18; spacing: 1.4
        visible: root.levelsVisible
        Repeater {
            model: 8
            Rectangle {
                required property int index
                y: (meter.height - height) / 2
                antialiasing: true
                width: 1.65; radius: width / 2
                height: 2 + 14 * (Media.levels[index] || 0)
                color: Theme.mediaAccent
                opacity: Media.playing ? 1 : 0.43
                Behavior on height {
                    NumberAnimation { duration: Media.playing ? 42 : 185; easing.type: Easing.OutSine }
                }
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
        }
    }
    Marquee {
        id: ticker
        x: root.levelsVisible ? meter.x + meter.width + 9 : cover.x + cover.width + 8
        width: Math.max(0, (root.transportVisible ? transport.x - 7 : root.width - 7) - x)
        height: parent.height
        visible: width >= 23
        artist: Media.artist
        track: Media.title
        playerName: Media.player?.identity ?? ""
    }
    HitArea {
        id: mediaHit
        width: root.transportVisible ? transport.x : root.width
        height: parent.height
        visualFeedback: false
        description: "Now playing"
        onClicked: root.menuRequested()
    }
    Item {
        id: transport
        anchors.right: parent.right; anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 70; height: 24
        visible: root.transportVisible
        Row {
            anchors.centerIn: parent
            Control {
                width: 22; height: 24
                icon: "previous"; iconSize: 14
                feedbackColor: Theme.mediaHover
                tint: actionable ? Theme.mediaText : Theme.mediaMuted
                description: "Previous track"
                actionable: (Media.player?.canGoPrevious ?? false) && root.transportVisible
                onClicked: Media.player?.previous()
            }
            Control {
                width: 26; height: 24
                icon: Media.playing ? "pause" : "play"; iconSize: 15
                feedbackColor: Theme.mediaHover
                tint: actionable ? Theme.mediaAccent : Theme.mediaMuted
                description: Media.playing ? "Pause" : "Play"
                actionable: (Media.player?.canTogglePlaying ?? false) && root.transportVisible
                onClicked: Media.player?.togglePlaying()
            }
            Control {
                width: 22; height: 24
                icon: "next"; iconSize: 14
                feedbackColor: Theme.mediaHover
                tint: actionable ? Theme.mediaText : Theme.mediaMuted
                description: "Next track"
                actionable: (Media.player?.canGoNext ?? false) && root.transportVisible
                onClicked: Media.player?.next()
            }
        }
    }
}
