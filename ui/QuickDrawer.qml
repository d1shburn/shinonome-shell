pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import QtQuick.Controls.Basic as Basic
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Widgets
import "../services"

FocusScope {
    id: root
    required property string mode
    required property bool opened
    signal dismissRequested()
    implicitWidth: mode === "launcher" ? 800 : 900
    implicitHeight: mode === "launcher" ? 420 : mode === "clipboard" ? 340 : 255
    readonly property string title: mode === "launcher" ? "Applications" : mode === "clipboard" ? "Clipboard" : "Wallpapers"
    readonly property string query: search.text.trim().toLocaleLowerCase()
    readonly property var applications: {
        if (mode !== "launcher") return []
        const words = query.split(/\s+/).filter(Boolean)
        return DesktopEntries.applications.values.filter(app => !app.noDisplay
            && words.every(word => [app.name, app.genericName, app.id].some(value => String(value || "").toLocaleLowerCase().includes(word))))
            .sort((a, b) => Number(b.name.toLocaleLowerCase().startsWith(query))
                - Number(a.name.toLocaleLowerCase().startsWith(query)) || a.name.localeCompare(b.name))
    }
    readonly property var clips: mode !== "clipboard" ? [] : ClipboardHistory.entries.filter(entry => !query || entry.text.toLocaleLowerCase().includes(query))
    readonly property int count: mode === "launcher" ? applications.length : mode === "clipboard" ? clips.length : wallpapers.count
    property int selected: 0

    FolderListModel {
        id: wallpapers
        folder: StandardPaths.writableLocation(StandardPaths.PicturesLocation) + "/Wallpapers"
        showDirs: false
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
        sortField: FolderListModel.Name
    }
    function resetSelection() {
        selected = 0
        if (mode === "wallpapers") for (let i = 0; i < wallpapers.count; i++) {
            if (wallpapers.get(i, "filePath") === Wallpaper.path) { selected = i; break }
        }
        positionSelection()
    }
    function positionSelection() {
        const view = mode === "launcher" ? appGrid : mode === "clipboard" ? clipList : wallpaperList
        if (count) view.positionViewAtIndex(selected, ListView.Contain)
    }
    function move(step) {
        if (!count) return
        selected = (selected + step + count) % count
        positionSelection()
    }
    function activate(index) {
        if (index < 0 || index >= count) return
        if (mode === "launcher") applications[index].execute()
        else if (mode === "clipboard") ClipboardHistory.restore(clips[index])
        else Wallpaper.select(wallpapers.get(index, "filePath"))
        dismissRequested()
    }
    onOpenedChanged: if (opened) {
        if (mode === "clipboard") ClipboardHistory.captureCurrent()
        search.clear(); resetSelection()
        Qt.callLater(() => mode === "wallpapers" ? root.forceActiveFocus() : search.forceActiveFocus())
    }
    onCountChanged: selected = Math.max(0, Math.min(selected, count - 1))
    Keys.onLeftPressed: move(-1)
    Keys.onRightPressed: move(1)
    Keys.onUpPressed: move(mode === "launcher" ? -4 : -1)
    Keys.onDownPressed: move(mode === "launcher" ? 4 : 1)
    Keys.onReturnPressed: activate(selected)
    Keys.onEnterPressed: activate(selected)
    Keys.onDeletePressed: if (mode === "clipboard" && clips[selected]) ClipboardHistory.remove(clips[selected])

    Rectangle { anchors.fill: parent; radius: 25; color: Theme.surface }
    Row {
        x: 20; y: 14; width: 170; height: 36; spacing: 10
        visible: root.mode === "wallpapers"
        Icon { name: root.mode === "launcher" ? "overview" : root.mode === "clipboard" ? "content_copy" : "wallpaper"; size: 22; tint: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
        Label { text: root.title; font.pixelSize: 20; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
    }
    Rectangle {
        x: root.mode === "wallpapers" ? 190 : 18
        y: 13; width: parent.width - x - 18; height: 38; radius: 13
        visible: root.mode !== "wallpapers"
        color: search.activeFocus ? Theme.raised : Theme.low
        Behavior on color { ColorAnimation { duration: 130 } }
        Icon { name: "search"; size: 18; tint: Theme.muted; x: 12; anchors.verticalCenter: parent.verticalCenter }
        TextInput {
            id: search
            x: 40; width: parent.width - 52; height: parent.height
            verticalAlignment: TextInput.AlignVCenter; font.family: Theme.family; font.pixelSize: 14; color: Theme.ink
            selectionColor: Theme.selection; clip: true
            onTextChanged: root.resetSelection()
            Keys.onLeftPressed: root.move(-1); Keys.onRightPressed: root.move(1)
            Keys.onUpPressed: root.move(root.mode === "launcher" ? -4 : -1)
            Keys.onDownPressed: root.move(root.mode === "launcher" ? 4 : 1)
            Keys.onReturnPressed: root.activate(root.selected); Keys.onEnterPressed: root.activate(root.selected)
        }
        Label { x: 40; width: parent.width - 52; height: parent.height; visible: !search.text; text: root.mode === "launcher" ? "Search applications" : "Search clipboard history"; color: Theme.muted }
    }

    GridView {
        id: appGrid
        x: 16; y: 62; width: parent.width - 32; height: parent.height - y - 16
        visible: root.mode === "launcher"; enabled: visible; clip: true; boundsBehavior: Flickable.StopAtBounds
        cellWidth: width / 4; cellHeight: 112; model: root.applications
        delegate: Item {
            id: appCell
            required property int index
            required property var modelData
            width: appGrid.cellWidth; height: appGrid.cellHeight
            Rectangle {
                id: appTile
                anchors.fill: parent; anchors.margins: 5; radius: 17
                color: root.selected === appCell.index ? Theme.selection : appHit.hovered ? Theme.hover : Theme.low
                Behavior on color { ColorAnimation { duration: 130 } }
                Image { id: appIcon; x: 14; width: 46; height: 46; anchors.verticalCenter: parent.verticalCenter; source: appCell.modelData.icon ? Quickshell.iconPath(appCell.modelData.icon, true) : ""; fillMode: Image.PreserveAspectFit; asynchronous: true }
                Icon { name: "overview"; size: 34; tint: Theme.primary; anchors.centerIn: appIcon; visible: appIcon.status !== Image.Ready }
                Label { x: 72; y: 22; width: parent.width - x - 12; height: 26; text: appCell.modelData.name || ""; font.pixelSize: 14; font.weight: Font.DemiBold }
                Label { x: 72; y: 49; width: parent.width - x - 12; height: 38; text: appCell.modelData.genericName || "Application"; color: Theme.muted; font.pixelSize: 11; maximumLineCount: 2; wrapMode: Text.Wrap }
                HitArea { id: appHit; anchors.fill: parent; visualFeedback: false; feedbackRadius: appTile.radius; description: appCell.modelData.name || "Application"; onClicked: root.activate(appCell.index) }
            }
        }
        Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
    }

    ListView {
        id: clipList
        x: 17; y: 64; width: parent.width - 34; height: parent.height - y - 17
        visible: root.mode === "clipboard"; enabled: visible; orientation: ListView.Horizontal; spacing: 10; clip: true
        boundsBehavior: Flickable.StopAtBounds; model: root.clips
        delegate: Rectangle {
            id: clipTile
            required property int index
            required property var modelData
            width: 272; height: clipList.height - 8; radius: 18
            color: root.selected === index ? Theme.selection : clipHit.hovered ? Theme.hover : Theme.low
            Behavior on color { ColorAnimation { duration: 130 } }
            Label { x: 14; y: 14; width: parent.width - 28; height: parent.height - 65; text: clipTile.modelData.text; verticalAlignment: Text.AlignTop; maximumLineCount: 8; wrapMode: Text.Wrap; elide: Text.ElideRight; font.pixelSize: 12 }
            Row {
                z: 2
                anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 9; spacing: 5
                HitArea { width: 32; height: 32; circle: 30; description: clipTile.modelData.pinned ? "Unpin" : "Pin"; onClicked: ClipboardHistory.togglePin(clipTile.modelData)
                    Icon { anchors.centerIn: parent; name: "keep"; size: 16; tint: clipTile.modelData.pinned ? Theme.primary : Theme.muted }
                }
                HitArea { width: 32; height: 32; circle: 30; description: "Copy"; onClicked: root.activate(clipTile.index)
                    Icon { anchors.centerIn: parent; name: "content_copy"; size: 16; tint: Theme.muted }
                }
            }
            HitArea { id: clipHit; anchors.fill: parent; z: 1; visualFeedback: false; description: "Paste clipboard entry"; onClicked: root.activate(clipTile.index) }
        }
        Basic.ScrollBar.horizontal: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
        WheelHandler { orientation: Qt.Vertical; onWheel: event => clipList.contentX = Math.max(0, Math.min(clipList.contentWidth - clipList.width, clipList.contentX - event.angleDelta.y)) }
    }

    ListView {
        id: wallpaperList
        x: 17; y: 58; width: parent.width - 34; height: parent.height - y - 18
        visible: root.mode === "wallpapers"; enabled: visible; orientation: ListView.Horizontal; spacing: 10; clip: true
        boundsBehavior: Flickable.StopAtBounds; model: wallpapers
        delegate: Rectangle {
            id: wallpaperTile
            required property int index
            readonly property string path: wallpapers.get(index, "filePath") || ""
            width: 250; height: wallpaperList.height - 9; radius: 16
            color: root.selected === index ? Theme.primary : Theme.low
            Behavior on color { ColorAnimation { duration: 135 } }
            ClippingRectangle { anchors.fill: parent; anchors.margins: 4; radius: 13; color: Theme.low
                Image { anchors.fill: parent; source: wallpapers.get(wallpaperTile.index, "fileUrl") || ""; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(375, 245); asynchronous: true }
            }
            HitArea { anchors.fill: parent; visualFeedback: false; description: wallpaperTile.path.split("/").pop(); onClicked: root.activate(wallpaperTile.index) }
        }
        Basic.ScrollBar.horizontal: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
        WheelHandler { orientation: Qt.Vertical; onWheel: event => wallpaperList.contentX = Math.max(0, Math.min(wallpaperList.contentWidth - wallpaperList.width, wallpaperList.contentX - event.angleDelta.y)) }
    }
    Label { anchors.centerIn: parent; color: Theme.muted; visible: !root.count; text: root.mode === "launcher" ? "No applications found" : root.mode === "clipboard" ? "Clipboard history is empty" : "No wallpapers found" }
}
