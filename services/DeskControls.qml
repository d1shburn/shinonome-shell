pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire

Singleton {
    id: root
    property bool opened: false
    property bool audioPageVisible: false
    property bool wifiPageVisible: false
    property bool bluetoothPageVisible: false
    property var identity: ({})
    property string feedback: ""
    readonly property string python: Quickshell.env("SHINONOME_PYTHON") || "python3"
    readonly property string helper: Quickshell.shellPath("helpers/control_center.py")
    readonly property bool wifiAvailable: Networking.wifiHardwareEnabled && Networking.backend !== NetworkBackendType.None
    readonly property bool wifiOn: SystemState.wifiEnabled
    readonly property var wifiDevices: Networking.devices.values.filter(device => device.type === DeviceType.Wifi)
    readonly property var networks: {
        if (!wifiPageVisible || !wifiOn) return []
        const available = []
        for (const device of wifiDevices) {
            for (const network of device.networks.values) {
                if (network.name) available.push(network)
            }
        }
        return available.sort((a, b) => Number(b.connected) - Number(a.connected) || a.name.localeCompare(b.name))
    }
    readonly property var connectedNetwork: {
        if (!opened || !wifiOn) return null
        for (const device of wifiDevices) {
            const network = device.networks.values.find(entry => entry.connected && entry.name)
            if (network) return network
        }
        return null
    }
    property var wifiTarget: null
    property bool wifiNeedsSecret: false
    property string wifiOperation: ""
    property string wifiError: ""
    property bool wifiScanning: false
    readonly property var adapter: SystemState.adapter
    readonly property var bluetoothDevices: bluetoothPageVisible && adapter?.enabled ? Bluetooth.devices.values
        .filter(device => !device.blocked && device.adapter === adapter)
        .sort((a, b) => Number(b.connected) - Number(a.connected) || a.name.localeCompare(b.name))
        : []
    readonly property var connectedBluetooth: opened && adapter?.enabled ? Bluetooth.devices.values
        .filter(device => device.connected && !device.blocked && device.adapter === adapter)
        .sort((a, b) => a.name.localeCompare(b.name))[0] ?? null : null
    property bool scanning: false
    property var bluetoothTarget: null
    property string bluetoothOperation: ""
    property string bluetoothError: ""
    property var pairTarget: null
    property string pairPrompt: ""
    property string pairCode: ""
    readonly property var sink: SystemState.sink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var outputs: audioPageVisible ? Pipewire.nodes.values.filter(node => node.isSink && !node.isStream &&
        (node.type & PwNodeType.Audio) !== 0 && !Equalizer.isFilterNode(node)) : []
    readonly property var inputs: audioPageVisible ? Pipewire.nodes.values.filter(node => !node.isSink && !node.isStream &&
        (node.type & PwNodeType.Audio) !== 0 && (node.type & PwNodeType.Source) !== 0 &&
        node.properties["device.class"] !== "monitor") : []
    property bool nightActive: false
    property bool caffeine: false
    property bool caffeineProtected: false
    property var light: null
    property real lightValue: -1

    onOpenedChanged: {
        if (opened) {
            if (!identity.user) refresh()
        } else {
            wifiNeedsSecret = false
            wifiError = ""
            bluetoothError = ""
            stopScan()
            cancelPair()
        }
    }
    onBluetoothPageVisibleChanged: if (!bluetoothPageVisible) stopScan()
    onWifiDevicesChanged: Qt.callLater(scanWifi)
    onWifiPageVisibleChanged: updateWifiScan()
    onWifiOnChanged: updateWifiScan()
    onAdapterChanged: {
        scanning = false
        discovery.stop()
        cancelPair()
    }
    Connections {
        target: root.adapter
        function onEnabledChanged() {
            if (!root.adapter.enabled) {
                root.stopScan()
                root.cancelPair()
            }
        }
    }
    function report(text) { feedback = text; notice.restart() }
    function refresh() {
        if (snapshot.running) return
        snapshot.running = true
    }
    function setAvatar(path) {
        if (avatarWriter.running) return
        avatarWriter.exec(path ? [root.python, helper, "set-avatar", path] : [root.python, helper, "remove-avatar"])
    }
    Component.onCompleted: refresh()
    FileView {
        id: backlightLevel
        readonly property string directory: root.light?.kind === "backlight" ? "/sys/class/backlight/" + root.light.id : ""
        property bool useActual: true
        path: directory ? directory + (useActual ? "/actual_brightness" : "/brightness") : ""
        onDirectoryChanged: useActual = true
        onLoadFailed: if (useActual) useActual = false
        blockLoading: false
        blockAllReads: false
        onLoaded: {
            const value = Number(text().trim())
            if (path && Number.isFinite(value) && !brightness.running && !root.brightnessPending) {
                if (root.light.value !== value)
                    root.light = Object.assign({}, root.light, {value})
                root.lightValue = value
            }
        }
    }
    Timer {
        interval: 350; repeat: true; running: !!backlightLevel.path
        onTriggered: backlightLevel.reload()
    }
    function scanWifi() {
        const enabled = wifiPageVisible && wifiOn
        for (const device of wifiDevices) {
            if (device.scannerEnabled !== enabled) device.scannerEnabled = enabled
        }
    }
    function updateWifiScan() {
        scanWifi()
        wifiScanning = wifiPageVisible && wifiOn
        if (wifiScanning) wifiScanNotice.restart()
        else wifiScanNotice.stop()
    }
    Timer { id: wifiScanNotice; interval: 5500; onTriggered: root.wifiScanning = false }
    function toggleWifi() { if (wifiAvailable) Networking.wifiEnabled = !wifiOn }
    function runWifi(network, operation) {
        if (!network || wifiOperation) return
        wifiTarget = network
        wifiError = ""
        wifiNeedsSecret = false
        wifiOperation = operation
        wifiTimeout.restart()
        if (operation === "connect") network.connect()
        else if (operation === "disconnect") network.disconnect()
        else if (operation === "forget") network.forget()
        updateWifiOperation()
    }
    function updateWifiOperation() {
        if (!wifiOperation) return
        if (!wifiTarget || (wifiOperation === "connect" && wifiTarget.connected)
            || (wifiOperation === "disconnect" && !wifiTarget.connected)
            || (wifiOperation === "forget" && !wifiTarget.known)) finishWifi()
    }
    function finishWifi(error) {
        wifiTimeout.stop()
        wifiOperation = ""
        wifiError = error || ""
    }
    function supportedSecret(network) {
        return [WifiSecurityType.WpaPsk, WifiSecurityType.Wpa2Psk, WifiSecurityType.Sae].includes(network.security)
    }
    function sendWifiSecret(password) {
        if (!wifiTarget || !wifiNeedsSecret || password.length < 8) return
        wifiNeedsSecret = false
        wifiOperation = "connect"
        wifiError = ""
        wifiTimeout.restart()
        wifiTarget.connectWithPsk(password)
    }
    Timer {
        id: wifiTimeout
        interval: 22000
        onTriggered: root.finishWifi(root.wifiOperation === "forget" ? "The saved profile could not be removed."
            : "NetworkManager did not finish the request.")
    }
    Connections {
        target: root.wifiTarget
        function onConnectedChanged() { root.updateWifiOperation() }
        function onKnownChanged() { root.updateWifiOperation() }
        function onConnectionFailed(reason) {
            if (reason === ConnectionFailReason.NoSecrets && root.supportedSecret(root.wifiTarget)) {
                root.finishWifi()
                root.wifiNeedsSecret = root.wifiPageVisible
            } else {
                root.finishWifi(reason === ConnectionFailReason.NoSecrets ? "This network requires a saved NetworkManager profile."
                    : reason === ConnectionFailReason.WifiAuthTimeout ? "Wi-Fi authentication timed out."
                    : reason === ConnectionFailReason.WifiNetworkLost ? "This network is no longer in range."
                    : "NetworkManager could not connect.")
            }
        }
    }

    function toggleBluetooth() {
        if (!adapter) return
        if (adapter.enabled) {
            stopScan()
            cancelPair()
        }
        adapter.enabled = !adapter.enabled
    }
    function toggleScan() {
        if (!adapter?.enabled) return
        if (scanning) stopScan()
        else {
            scanning = true
            adapter.discovering = true
            discovery.start()
        }
    }
    function stopScan() {
        if (scanning && adapter) adapter.discovering = false
        scanning = false
        discovery.stop()
    }
    function runBluetooth(device, operation) {
        if (!device || pairing.running || blueAction.running) return
        bluetoothTarget = device
        bluetoothError = ""
        bluetoothOperation = operation
        if (operation === "pair") {
            pairTarget = device
            pairPrompt = "waiting"
            pairing.exec([root.python, helper, "pair", device.dbusPath])
        } else {
            blueAction.exec([root.python, helper, "bluetooth", operation, device.dbusPath])
        }
    }
    Process {
        id: blueAction
        stdout: SplitParser {
            onRead: line => {
                const response = JSON.parse(line)
                if (response.error) root.bluetoothError = response.error
            }
        }
        onExited: code => {
            if (code !== 0 && !root.bluetoothError) root.bluetoothError = "BlueZ could not finish the request."
            root.bluetoothOperation = ""
        }
    }
    function respondPair(value) {
        if (!pairing.running) return
        pairPrompt = "waiting"
        pairing.write(JSON.stringify({value}) + "\n")
    }
    function cancelPair() {
        if (pairing.running) pairing.write('{"reject":true}\n')
        pairTarget = null
        pairPrompt = ""
        pairCode = ""
    }
    Process {
        id: pairing
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (!root.pairTarget) return
                const state = JSON.parse(line)
                if (state.error) root.bluetoothError = state.error
                else if (state.paired) {
                    root.pairTarget = null
                    root.pairPrompt = ""
                    root.pairCode = ""
                } else {
                    root.pairPrompt = state.prompt || "waiting"
                    root.pairCode = state.code || ""
                }
            }
        }
        onExited: {
            if (root.pairTarget && !root.bluetoothError) root.bluetoothError = "Pairing ended."
            root.pairTarget = null
            root.pairPrompt = ""
            root.pairCode = ""
            root.bluetoothOperation = ""
        }
    }
    Timer { id: discovery; interval: 15000; onTriggered: root.stopScan() }

    function selectAudio(node, input) {
        if (input) Pipewire.preferredDefaultAudioSource = node
        else Pipewire.preferredDefaultAudioSink = node
    }
    PwObjectTracker {
        objects: root.audioPageVisible ? [root.source, ...root.outputs, ...root.inputs].filter(Boolean) : []
    }

    property var volumeWrites: new Map()
    function setVolume(audio, value) {
        if (!audio) return
        volumeWrites.set(audio, value)
        volumeDelay.start()
    }
    Timer {
        id: volumeDelay
        interval: 40
        onTriggered: {
            for (const [audio, value] of root.volumeWrites) {
                if (audio && audio.volume !== value) audio.volume = value
            }
            root.volumeWrites.clear()
        }
    }

    property bool brightnessPending: false
    function setBrightness(relative) {
        if (!light || lightValue < 0) return
        const value = Math.max(light.kind === "ddc" ? 0 : 1, Math.round(relative * light.max))
        if (value === lightValue) return
        lightValue = value
        brightnessPending = true
        scheduleBrightness()
    }
    function scheduleBrightness() {
        if (brightnessPending && !brightness.running && !snapshot.running) brightnessDelay.start()
    }
    Timer {
        id: brightnessDelay
        interval: root.light?.kind === "ddc" ? 180 : 65
        onTriggered: {
            if (!root.light || brightness.running || snapshot.running) return
            root.brightnessPending = false
            brightness.writing = true
            brightness.exec([root.python, root.helper, "brightness", root.light.kind, root.light.id, String(root.lightValue), String(root.light.max)])
        }
    }
    Timer {
        interval: 3200
        repeat: true
        running: root.opened && root.light?.kind === "ddc"
        onTriggered: {
            if (brightness.running || snapshot.running || root.brightnessPending) return
            brightness.writing = false
            brightness.exec([root.python, root.helper, "brightness", "ddc", root.light.id])
        }
    }
    Process {
        id: brightness
        property bool writing: false
        property string error: ""
        stdout: SplitParser {
            onRead: line => {
                const result = JSON.parse(line)
                if (result.brightness) {
                    root.light = result.brightness
                    if (!root.brightnessPending) root.lightValue = root.light.value
                } else if (brightness.writing && result.error) brightness.error = result.error
            }
        }
        onExited: code => {
            if (writing && (code || error)) {
                if (!root.brightnessPending) root.lightValue = root.light?.value ?? -1
                root.report(error || "Could not update display brightness.")
            }
            error = ""
            root.scheduleBrightness()
        }
    }
    Process {
        id: snapshot
        command: [root.python, root.helper, "info"]
        onExited: root.scheduleBrightness()
        stdout: SplitParser {
            onRead: line => {
                try {
                    const result = JSON.parse(line)
                    if (result.user) root.identity = result
                    if (result.brightness || result.ddc !== undefined) {
                        root.light = result.brightness ?? result.ddc
                        if (!brightness.running && !root.brightnessPending)
                            root.lightValue = root.light?.value ?? -1
                    }
                } catch (error) { console.warn("Shinonome Shell Control Center:", error.message) }
            }
        }
    }
    Process {
        id: avatarWriter
        stdout: SplitParser {
            onRead: line => {
                try {
                    const result = JSON.parse(line)
                    if (result.avatar !== undefined)
                        root.identity = Object.assign({}, root.identity, {avatar: result.avatar ? result.avatar + "?v=" + Date.now() : ""})
                    else if (result.error) root.report(result.error)
                } catch (error) { root.report("Could not update the avatar.") }
            }
        }
        onExited: code => { if (code !== 0 && !root.feedback) root.report("Could not update the avatar.") }
    }
    Timer { id: notice; interval: 4200; onTriggered: root.feedback = "" }

    function toggleNight() {
        if (night.running) night.write("\n")
        else night.running = true
    }
    function toggleCaffeine() {
        caffeine = !caffeine
        if (caffeine) idle.running = true
        else if (idle.running) idle.write("\n")
    }
    component Hold: Process {
        id: process
        required property string operation
        property bool held: false
        command: [root.python, root.helper, operation]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const result = JSON.parse(line)
                if (result.ready) process.held = true
                else if (result.error) root.report(result.error)
            }
        }
        onExited: held = false
    }
    Hold { id: night; operation: "night"; onHeldChanged: root.nightActive = held }
    Hold { id: idle; operation: "idle"; onHeldChanged: root.caffeineProtected = held }
}
