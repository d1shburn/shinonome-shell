pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import QtQuick.Controls.Basic as Basic
import Qt.labs.folderlistmodel
import Quickshell.Widgets
import "../services"

FocusScope {
    id: root
    signal accepted(string path)
    signal cancelled()
    property url folder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
    property string selectedPath: ""
    focus: true
    Keys.onEscapePressed: cancelled()

    FolderListModel {
        id: files
        folder: root.folder
        showDirs: true; showDirsFirst: true; showDotAndDotDot: false
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]
        sortField: FolderListModel.Name
    }

    Rectangle { anchors.fill: parent; radius: 22; color: Theme.raised }
    Row {
        x: 14; y: 13; width: parent.width - 28; height: 38; spacing: 8
        HitArea {
            width: 38; height: 38; circle: 36; description: "Parent folder"
            enabled: String(files.parentFolder).length > 0
            onClicked: { root.folder = files.parentFolder; root.selectedPath = "" }
            Icon { anchors.centerIn: parent; name: "back"; size: 18; tint: parent.enabled ? Theme.ink : Theme.muted }
        }
        Label {
            width: parent.width - 92; height: parent.height
            text: decodeURIComponent(String(root.folder).replace(/^file:\/\//, ""))
            color: Theme.muted; elide: Text.ElideMiddle; font.pixelSize: 12
        }
        HitArea {
            width: 38; height: 38; circle: 36; description: "Close"
            onClicked: root.cancelled()
            Icon { anchors.centerIn: parent; name: "close"; size: 18; tint: Theme.muted }
        }
    }
    GridView {
        id: grid
        x: 14; y: 61; width: parent.width - 28; height: parent.height - 123
        clip: true; boundsBehavior: Flickable.StopAtBounds
        cellWidth: width / 3; cellHeight: 112; model: files
        delegate: Item {
            id: cell
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            readonly property bool directory: files.get(index, "fileIsDir")
            readonly property string path: files.get(index, "filePath") || ""
            Rectangle {
                id: tile
                anchors.fill: parent; anchors.margins: 4; radius: 16
                color: root.selectedPath === cell.path ? Theme.selection : tileMouse.containsMouse ? Theme.hover : Theme.low
                Behavior on color { ColorAnimation { duration: 120 } }
                ClippingRectangle {
                    anchors.fill: parent; anchors.margins: 5; radius: 12; color: Theme.low
                    Image {
                        anchors.fill: parent; visible: !cell.directory
                        source: files.get(cell.index, "fileUrl") || ""; fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(220, 160); asynchronous: true
                    }
                    Icon { anchors.centerIn: parent; visible: cell.directory; name: "folder"; size: 31; tint: Theme.primary }
                }
                MouseArea {
                    id: tileMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (cell.directory) { root.folder = files.get(cell.index, "fileUrl"); root.selectedPath = "" }
                        else root.selectedPath = cell.path
                    }
                    onDoubleClicked: if (!cell.directory) root.accepted(cell.path)
                }
            }
        }
        Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
    }
    Rectangle {
        x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 13
        width: parent.width - 28; height: 44; radius: 14
        color: root.selectedPath ? Theme.primary : Theme.low
        Behavior on color { ColorAnimation { duration: 130 } }
        Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "image"; size: 18; tint: root.selectedPath ? Theme.onPrimary : Theme.muted }
        Label { x: 42; width: parent.width - 55; height: parent.height; text: root.selectedPath ? "Use selected image" : "Select an image"; color: root.selectedPath ? Theme.onPrimary : Theme.muted; font.weight: Font.DemiBold }
        HitArea { anchors.fill: parent; enabled: !!root.selectedPath; description: "Use selected image"; visualFeedback: false; onClicked: root.accepted(root.selectedPath) }
    }
}
