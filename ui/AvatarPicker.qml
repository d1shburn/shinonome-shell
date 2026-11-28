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
    property bool hasAvatar: false
    property url folder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        || StandardPaths.writableLocation(StandardPaths.HomeLocation)
    property string selectedPath: ""
    property url selectedUrl: ""
    property string selectedName: ""
    readonly property bool canAccept: preview.status === Image.Ready && selectedPath !== ""
    implicitWidth: 640
    implicitHeight: 475

    function openFolder(url) {
        if (!url || String(folder) === String(url)) return
        folder = url
        grid.currentIndex = -1
        grid.positionViewAtBeginning()
        select("", "", "")
        grid.forceActiveFocus()
    }
    function select(path, url, name) {
        selectedPath = path
        selectedUrl = url
        selectedName = name
    }
    function confirm() { if (canAccept) accepted(selectedPath) }
    function focusFiles() { grid.forceActiveFocus() }
    Keys.onEscapePressed: cancelled()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Backspace) {
            root.openFolder(files.parentFolder)
            event.accepted = true
        } else if (event.key === Qt.Key_Return && (event.modifiers & Qt.ControlModifier)) {
            root.confirm()
            event.accepted = true
        }
    }

    FolderListModel {
        id: files
        folder: root.folder
        showDirs: true; showDirsFirst: true; showDotAndDotDot: false
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp"]
        sortField: FolderListModel.Name
    }

    Rectangle {
        anchors.fill: parent; radius: 24; color: Theme.surface
        border.color: Theme.hover
    }
    MouseArea { anchors.fill: parent; onWheel: event => event.accepted = true }
    Label {
        x: 19; y: 12; width: parent.width - 38; height: 36
        text: "Choose an avatar"; font.pixelSize: 20; font.weight: Font.DemiBold
    }
    Row {
        id: shortcuts
        x: 17; y: 54; spacing: 7
        Repeater {
            model: [
                {name: "Home", location: StandardPaths.HomeLocation},
                {name: "Pictures", location: StandardPaths.PicturesLocation},
                {name: "Downloads", location: StandardPaths.DownloadLocation}
            ]
            Action {
                required property var modelData
                readonly property url location: StandardPaths.writableLocation(modelData.location)
                text: modelData.name
                enabled: String(location) !== ""
                selected: String(root.folder) === String(location)
                onClicked: root.openFolder(location)
            }
        }
    }
    Surface {
        x: 17; y: 94; width: parent.width - 34; height: 35; radius: 10; color: Theme.low
        HitArea {
            id: parentFolder
            x: 2; width: 35; height: parent.height; description: "Parent folder"
            enabled: String(files.parentFolder) !== ""
            onClicked: root.openFolder(files.parentFolder)
            Icon { anchors.centerIn: parent; name: "back"; size: 17; tint: parent.enabled ? Theme.ink : Theme.muted }
        }
        Label {
            x: 42; width: parent.width - 54; height: parent.height
            text: decodeURIComponent(String(root.folder).replace(/^file:\/\//, ""))
            color: Theme.muted; elide: Text.ElideMiddle; font.pixelSize: 12
        }
    }
    Surface {
        id: browser
        x: 17; y: 139
        width: parent.width - x - sidebar.width - 26
        height: footer.y - y - 10
        color: Theme.low; radius: 14
        GridView {
            id: grid
            anchors.fill: parent; anchors.margins: 5
            clip: true; boundsBehavior: Flickable.StopAtBounds
            cellWidth: width / Math.max(1, Math.floor(width / 108))
            cellHeight: 100
            model: files
            keyNavigationEnabled: true
            activeFocusOnTab: true
            onCurrentItemChanged: if (currentItem) currentItem.previewFile()
            Keys.onReturnPressed: event => {
                if (event.modifiers & Qt.ControlModifier) root.confirm()
                else if (currentItem) currentItem.activate()
            }
            Keys.onEnterPressed: if (currentItem) currentItem.activate()
            delegate: Item {
                id: cell
                required property int index
                required property bool fileIsDir
                required property string filePath
                required property string fileName
                required property url fileUrl
                width: grid.cellWidth; height: grid.cellHeight

                function previewFile() {
                    if (fileIsDir) root.select("", "", "")
                    else root.select(filePath, fileUrl, fileName)
                }
                function activate() {
                    if (fileIsDir) root.openFolder(fileUrl)
                    else { previewFile(); root.confirm() }
                }

                Surface {
                    anchors.fill: parent; anchors.margins: 3; radius: 11
                    color: grid.currentIndex === cell.index ? Theme.selection : tileMouse.hovered ? Theme.hover : Theme.low
                    scale: tileMouse.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 100 } }
                    ClippingRectangle {
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 5 }
                        height: 64; radius: 8; color: Theme.raised
                        Image {
                            id: thumbnail
                            anchors.fill: parent
                            source: cell.fileIsDir ? "" : cell.fileUrl
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(240, 160); asynchronous: true
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: cell.fileIsDir || thumbnail.status !== Image.Ready
                            name: cell.fileIsDir ? "folder" : "image"
                            size: 26; tint: Theme.primary
                        }
                    }
                    Label {
                        x: 5; y: 71; width: parent.width - 10; height: 19
                        text: cell.fileName; font.pixelSize: 10
                        horizontalAlignment: Text.AlignHCenter
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent; hoverEnabled: true
                        readonly property bool hovered: containsMouse
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            grid.forceActiveFocus()
                            grid.currentIndex = cell.index
                            if (cell.fileIsDir) root.openFolder(cell.fileUrl)
                            else cell.previewFile()
                        }
                        onDoubleClicked: if (!cell.fileIsDir) cell.activate()
                    }
                }
            }
            Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
        }
        Label {
            anchors.fill: parent
            visible: grid.count === 0
            text: "No images or folders"
            color: Theme.muted
            horizontalAlignment: Text.AlignHCenter
        }
    }
    Surface {
        id: sidebar
        anchors.right: parent.right; anchors.rightMargin: 17
        y: browser.y; width: root.width >= 520 ? 174 : 115; height: browser.height
        radius: 14; color: Theme.low
        Label {
            x: 12; y: 8; width: parent.width - 24; height: 24
            text: "Preview"; font.weight: Font.DemiBold
        }
        ClippingRectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40; width: Math.max(1, Math.min(parent.width - 24, parent.height - 82))
            height: width; radius: Math.min(19, width / 4)
            color: Theme.raised
            Icon {
                anchors.centerIn: parent; name: "person"; size: 34; tint: Theme.muted
                opacity: 1 - preview.opacity
            }
            Image {
                id: preview
                anchors.fill: parent
                source: root.selectedUrl
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(320, 320); asynchronous: true
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 145 } }
            }
        }
        Label {
            anchors.bottom: parent.bottom; anchors.bottomMargin: 8
            x: 10; width: parent.width - 20; height: 26
            text: preview.status === Image.Error ? "Cannot open image" : root.selectedName || "Select an image"
            horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; color: Theme.muted
        }
    }

    Item {
        id: footer
        x: 17; width: parent.width - 34; height: 35
        anchors.bottom: parent.bottom; anchors.bottomMargin: 13
        Action {
            text: "Remove avatar"; visible: root.hasAvatar
            onClicked: root.accepted("")
        }
        Row {
            anchors.right: parent.right; spacing: 7
            Action { text: "Cancel"; onClicked: root.cancelled() }
            Action { text: "Use image"; selected: true; enabled: root.canAccept; onClicked: root.confirm() }
        }
    }

    component Action: Basic.Button {
        id: action
        property bool selected: false
        implicitWidth: caption.implicitWidth + 22
        implicitHeight: 34
        opacity: enabled ? 1 : 0.45
        contentItem: Label {
            id: caption
            text: action.text; font.pixelSize: 12
            color: action.selected ? Theme.onPrimary : Theme.ink
            horizontalAlignment: Text.AlignHCenter
        }
        background: Surface {
            radius: 10
            color: action.selected ? Theme.primary
                : action.down || action.hovered || action.activeFocus ? Theme.hover : Theme.raised
            scale: action.down ? 0.965 : 1
            Behavior on scale { NumberAnimation { duration: 100 } }
        }
    }
}
