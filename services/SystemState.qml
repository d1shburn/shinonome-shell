pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire

Singleton {
    id: root
    property var readings: ({temperature: null, cpu: null, ram: null})
    property var history: []
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink?.audio ?? null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiConnected: Networking.devices.values.some(d => d.type === DeviceType.Wifi && d.connected)
    readonly property bool btConnected: Bluetooth.devices.values.some(d => d.connected)
    readonly property string volumeIcon: iconForVolume(audio)
    readonly property string audioIcon: sinkIcon(sink, Bluetooth.devices.values)
    readonly property string bluetoothAudioIcon: {
        const devices = Bluetooth.devices.values
        const outputs = [sink, ...Pipewire.nodes.values]
        const output = outputs.find(node => node?.isSink && !node.isStream && (node.type & PwNodeType.Audio) !== 0
            && isBluetoothSink(node) && bluetoothDevice(node, devices)?.connected !== false)
        return output ? sinkIcon(output, devices) : ""
    }
    function iconForVolume(level) {
        return !level || level.muted ? "volume_muted"
            : level.volume <= 0 ? "volume_zero" : level.volume <= 0.33 ? "volume_low" : "volume"
    }
    function isBluetoothSink(node) {
        const properties = node?.properties || {}
        return properties["device.bus"] === "bluetooth" || !!properties["api.bluez5.address"]
            || (node?.name || "").startsWith("bluez_output.")
    }
    function bluetoothDevice(node, devices) {
        const properties = node.properties || {}
        const address = String(properties["api.bluez5.address"] || properties["device.string"]
            || node.name.match(/bluez_output\.([0-9a-f_]{17})/i)?.[1] || "").replace(/_/g,":").toUpperCase()
        return address ? devices.find(item => item.address.toUpperCase() === address) : null
    }
    function sinkIcon(node, devices) {
        if (!isBluetoothSink(node)) return iconForVolume(node?.audio)

        const properties = node.properties || {}
        const matched = bluetoothDevice(node, devices)
        const device = matched?.connected ? matched : null
        const type = [device?.icon, properties["device.form-factor"], properties["device.icon-name"],
                      device?.name, node?.description].join(" ").toLowerCase()
        if (/earbuds?|earphones?|airpods/.test(type)) return "earbuds"
        if (/headset|hands.free|handset/.test(type)) return "headset"
        if (/headphon/.test(type)) return "headphones"
        if (/\btv\b|television|monitor/.test(type)) return "tv"
        return "speaker"
    }
    function adjustVolume(step) {
        if (audio) audio.volume = Math.max(0, Math.min(1, audio.volume + step))
    }
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    Process {
        id: collector
        command: [Quickshell.env("SHINONOME_PYTHON") || "python3", Quickshell.shellPath("helpers/metrics.py")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (!line) return
                root.readings = JSON.parse(line)
                root.history = [...root.history, root.readings].slice(-61)
            }
        }
        onExited: {
            root.readings = ({temperature: null, cpu: null, ram: null})
            root.history = []
            restart.start()
        }
    }
    Timer { id: restart; interval: 5000; onTriggered: collector.running = true }
}
