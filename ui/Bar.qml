pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../services"

Rectangle {
    id: bar
    required property string outputName
    signal menuRequested(string section)
    readonly property real clockCenter: timeTile.x + timeTile.width / 2
    readonly property real audioCenter: audioControlsLeft + status.volumeWidth / 2
    readonly property real mediaCenter: media.x + media.width / 2
    readonly property real resourcesCenter: metrics.x + metrics.width / 2
    readonly property rect clockBounds: Qt.rect(timeTile.x, timeTile.y,
        timeTile.visible ? timeTile.width : 0, timeTile.height)
    readonly property real audioControlsLeft: rightSide.x + status.x + status.volumeLeft
    readonly property date today: clock.date
    readonly property bool compact: width < 1330
    readonly property bool micro: width < 1100
    readonly property int inset: micro ? 5 : 13
    readonly property int gap: micro ? 4 : 7
    radius: 15
    color: Theme.surface
    Behavior on color { ColorAnimation { duration: 150 } }

    Workspaces {
        id: spaces
        x: bar.inset
        anchors.verticalCenter: parent.verticalCenter
        outputName: bar.outputName
        cell: 22
        capacity: 9
        dots: true
    }

    MediaWidget {
        id: media
        x: metrics.x - width - bar.gap
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.min(Media.player ? (bar.micro ? 202 : 300) : 109,
                                    metrics.x - spaces.x - spaces.width - 2 * bar.gap))
        visible: width >= 30
        onMenuRequested: bar.menuRequested("media")
    }

    Metrics {
        id: metrics
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        onActivated: bar.menuRequested("resources")
        compact: bar.compact
        valuesVisible: bar.width >= 790
    }

    SystemClock { id: clock; precision: SystemClock.Seconds }
    component ClockStack: Column {
        id: stack
        required property string upper
        required property string lower
        Label { height: 11; font.pixelSize: 10; font.weight: Font.DemiBold; text: stack.upper }
        Label { height: 11; font.pixelSize: 10; color: Theme.muted; text: stack.lower }
    }
    Surface {
        id: timeTile
        x: metrics.x + metrics.width + bar.gap
        readonly property real room: rightSide.x - x - bar.gap
        readonly property int padding: bar.micro ? 10 : 18
        readonly property real timeWidth: hours.implicitWidth + minutesSeconds.implicitWidth + timeRow.spacing
        readonly property bool withDate: room >= timeWidth + dateGroup.implicitWidth + 2 * timeRow.spacing + 1 + padding
        width: Math.min(Math.max(0, room), timeRow.implicitWidth + padding)
        visible: room >= timeWidth + padding
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.low
        HitArea {
            anchors.fill: parent
            description: "Calendar"
            feedbackRadius: timeTile.radius
            feedbackColor: Theme.hover
            hoverOpacity: 0.53
            pressOpacity: 0.78
            onClicked: bar.menuRequested("calendar")
        }
        Row {
            id: timeRow; anchors.centerIn: parent; spacing: 8
            Label {
                id: hours; anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 22
                font.weight: Font.DemiBold
                color: Theme.primary
                text: Qt.formatTime(clock.date, "HH")
            }
            ClockStack {
                id: minutesSeconds
                anchors.verticalCenter: parent.verticalCenter
                upper: Qt.formatTime(clock.date, "mm")
                lower: Qt.formatTime(clock.date, "ss")
            }
            Rectangle {
                visible: timeTile.withDate
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: 17; color: Theme.hover
            }
            Row {
                id: dateGroup
                visible: timeTile.withDate
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: 17; font.weight: Font.DemiBold
                    text: Qt.formatDate(clock.date, "dd")
                }
                ClockStack {
                    anchors.verticalCenter: parent.verticalCenter
                    upper: Qt.locale("en_GB").toString(clock.date, "ddd").toUpperCase()
                    lower: Qt.locale("en_GB").toString(clock.date, "MMM").toUpperCase()
                }
            }
        }
    }
    Row {
        id: rightSide
        anchors.right: parent.right; anchors.rightMargin: bar.inset
        anchors.verticalCenter: parent.verticalCenter
        spacing: bar.micro ? 4 : 8
        StatusControls {
            id: status
            compact: bar.compact; micro: bar.micro
            onDevicesRequested: bar.menuRequested("control-center")
            onAudioRequested: bar.menuRequested("audio")
        }
    }
}
