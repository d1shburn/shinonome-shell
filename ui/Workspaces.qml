pragma ComponentBehavior: Bound
import QtQuick
import "../services"

Surface {
    id: root
    required property string outputName
    property int capacity: 12
    property real cell: 21
    property bool dots: false
    readonly property real dotSize: 14
    readonly property real activeExtension: 14
    readonly property var allSpaces: Compositor.forOutput(outputName)
    readonly property int active: allSpaces.findIndex(w => w.active)
    readonly property int count: Math.min(capacity, allSpaces.length)
    readonly property int start: Math.max(0, Math.min(allSpaces.length - count, active - Math.floor(count / 2)))
    implicitWidth: count ? slots.implicitWidth + 14 : 0
    width: implicitWidth
    visible: count > 0
    color: Theme.low
    function step(direction) {
        const target = allSpaces[active + direction]
        if (target) Compositor.focus(target.id)
    }
    Rectangle {
        visible: !root.dots && root.active >= 0
        x: slots.x + (root.active - root.start) * root.cell + (root.cell - width) / 2
        width: Math.min(23, root.cell - 2)
        height: width
        radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.primary
        Behavior on x { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 135 } }
    }
    Row {
        id: slots
        x: 7; height: parent.height
        Repeater {
            model: root.count
            Item {
                id: slot
                required property int index
                readonly property var space: root.allSpaces[root.start + index]
                width: root.cell + (root.dots && space?.active ? root.activeExtension : 0)
                height: root.height
                Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.InOutCubic } }
                HitArea {
                    id: hit
                    anchors.fill: parent
                    visualFeedback: !root.dots
                    circle: Math.min(22, slot.width - 2)
                    hoverOpacity: slot.space?.active ? 0.13 : 0.60
                    pressOpacity: slot.space?.active ? 0.23 : 0.86
                    feedbackColor: slot.space?.active ? Theme.onPrimary : Theme.hover
                    description: "Workspace " + (slot.space?.number ?? "")
                    onClicked: if (slot.space) Compositor.focus(slot.space.id)
                    handlesWheel: true
                    onScrolled: direction => root.step(-direction)
                }
                Label {
                    anchors.centerIn: parent
                    text: slot.space?.number ?? ""
                    color: slot.space?.active ? Theme.onPrimary
                        : slot.space?.occupied ? Theme.ink : Theme.muted
                    font.weight: slot.space?.active ? Font.DemiBold : Font.Medium
                    visible: !root.dots
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: slot.width - root.cell + root.dotSize
                    height: root.dotSize; radius: height / 2
                    visible: root.dots
                    property color restingColor: slot.space?.active ? Theme.primary
                        : Theme.mix(Theme.low, Theme.muted, slot.space?.occupied ? 0.52 : 0.27)
                    property real interaction: hit.pressed ? 0.28 : hit.hovered ? 0.14 : 0
                    Behavior on interaction { NumberAnimation { duration: hit.pressed ? 75 : 125; easing.type: Easing.OutCubic } }
                    Behavior on restingColor { ColorAnimation { duration: 190; easing.type: Easing.InOutCubic } }
                    color: Theme.mix(restingColor, Theme.ink, interaction)
                }
            }
        }
    }
}
