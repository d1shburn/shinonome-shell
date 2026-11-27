import QtQuick
import "../services"

FocusScope {
    id: root
    required property string outputName
    signal selected(string geometry)
    signal cancelled()
    property point origin: Qt.point(0, 0)
    property point cursor: origin
    readonly property real selectionLeft: Math.min(origin.x, cursor.x)
    readonly property real selectionTop: Math.min(origin.y, cursor.y)
    readonly property real selectionWidth: Math.abs(cursor.x - origin.x)
    readonly property real selectionHeight: Math.abs(cursor.y - origin.y)

    focus: visible
    Keys.onEscapePressed: cancelled()

    Rectangle { anchors.fill: parent; color: "#72000000" }
    Rectangle {
        x: root.selectionLeft; y: root.selectionTop
        width: root.selectionWidth; height: root.selectionHeight
        color: "transparent"
        border.width: 2
        border.color: Theme.primary
        radius: 8
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: 6
            color: Theme.primary
            opacity: 0.08
        }
        Label {
            visible: root.selectionWidth > 80 && root.selectionHeight > 55
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            text: Math.round(root.selectionWidth) + " × " + Math.round(root.selectionHeight)
            color: Theme.white
            font.pixelSize: 12
        }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 24; width: hint.implicitWidth + 30; height: 38; radius: 13
        color: Theme.surface
        Label { id: hint; anchors.centerIn: parent; text: "Drag to select  ·  Esc to cancel"; color: Theme.ink }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.CrossCursor
        onPressed: mouse => {
            root.origin = Qt.point(mouse.x, mouse.y)
            root.cursor = root.origin
        }
        onPositionChanged: mouse => { if (pressed) root.cursor = Qt.point(mouse.x, mouse.y) }
        onReleased: mouse => {
            root.cursor = Qt.point(mouse.x, mouse.y)
            if (root.selectionWidth < 8 || root.selectionHeight < 8) return
            root.selected(Math.round(root.selectionLeft) + "," + Math.round(root.selectionTop) + " "
                + Math.round(root.selectionWidth) + "x" + Math.round(root.selectionHeight))
        }
    }
}
