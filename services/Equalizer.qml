pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var settings: ({enabled: false, bands: [], preamp: 0, preset: "Flat", custom: {}})
    property var presets: ({})
    property var frequencies: []
    property bool ready: false
    property bool active: false
    property bool audioError: false
    property bool storageError: false
    property real headroom: 0
    readonly property var presetNames: Object.keys(presets)
    readonly property bool customDirty: settings.preset === "Custom"
        && (settings.preamp !== settings.custom.preamp || settings.bands.some((db, i) => db !== settings.custom.bands?.[i]))

    function isFilterNode(node) { return node.name === "shinonome.equalizer.input" || node.name === "shinonome.equalizer.output" }

    function change(patch) {
        if (!ready) return
        settings = Object.assign({}, settings, patch)
        if (!sendTimer.running) sendTimer.start()
    }

    function selectPreset(name) {
        if (name === "Custom")
            change(Object.assign({}, settings.custom, {preset: name}))
        else if (presets[name])
            change({bands: presets[name], preamp: 0, preset: name})
    }

    function adjustBand(index, value) {
        const bands = settings.bands.slice()
        bands[index] = value
        change({bands, preset: "Custom"})
    }

    function saveCustom() {
        change({custom: {bands: settings.bands.slice(), preamp: settings.preamp}, preset: "Custom"})
    }

    Timer {
        id: sendTimer
        interval: 65
        onTriggered: if (root.ready) worker.write(JSON.stringify(root.settings) + "\n")
    }
    Process {
        id: worker
        command: [Quickshell.env("SHINONOME_PYTHON") || "python3", Quickshell.shellPath("helpers/equalizer.py")]
        stdinEnabled: true
        running: true
        onExited: {
            root.ready = false
            root.active = false
            root.audioError = true
        }
        stdout: SplitParser {
            onRead: line => {
                const message = JSON.parse(line)
                if (message.settings) {
                    root.settings = message.settings
                    root.presets = message.presets
                    root.frequencies = message.frequencies
                    root.ready = true
                }
                if (message.active !== undefined) root.active = message.active
                if (message.audioError !== undefined) root.audioError = message.audioError
                if (message.storageError !== undefined) root.storageError = message.storageError
                if (message.headroom !== undefined) root.headroom = message.headroom
            }
        }
    }
}
