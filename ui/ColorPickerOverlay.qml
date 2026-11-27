import QtQuick
import "../services"

FocusScope {
    id: root
    signal picked(real x, real y)
    signal cancelled()
    required property real originX
    required property real originY
    readonly property color sampledColor: ColorPicker.previewColor
    readonly property string sampledHex: ColorPicker.previewColor
    focus: visible
    Keys.onEscapePressed: cancelled()

    Rectangle { anchors.fill: parent; color: "#16000000" }
    Rectangle {
        id: cursorCard
        width: 132; height: 44; radius: 15
        x: Math.min(root.width - width - 14, pointer.mouseX + 18)
        y: Math.min(root.height - height - 14, pointer.mouseY + 18)
        color: Theme.surface
        Row {
            anchors.centerIn: parent; spacing: 9
            Rectangle {
                width: 27; height: 27; radius: 9
                color: root.sampledColor
            }
            Label { text: root.sampledHex; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        onPositionChanged: mouse => ColorPicker.sample(root.originX + mouse.x, root.originY + mouse.y)
        onClicked: mouse => root.picked(root.originX + mouse.x, root.originY + mouse.y)
    }
}
