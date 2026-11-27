pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string savedPath: ""
    readonly property string path: savedPath || Quickshell.env("SHINONOME_DEFAULT_WALLPAPER")
    readonly property url imageUrl: path ? "file://" + encodeURI(path).replace(/#/g, "%23") : ""

    function select(file) {
        if (!file || file === path) return
        savedPath = file
        saved.setText(file)
    }

    FileView {
        id: saved
        path: Quickshell.dataDir + "/wallpaper"
        preload: true
        printErrors: false
        onLoaded: if (!root.savedPath) root.savedPath = text().trim()
    }
}
