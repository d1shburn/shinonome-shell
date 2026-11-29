pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property bool opened: false
    property bool initialized: false
    property bool available: false
    property bool tun: false
    property string competingTunnel: ""
    property string active: ""
    property bool interrupted: false
    property string operation: ""
    property string error: ""
    property string probing: ""
    property var latencies: ({})
    property var subscriptions: []
    readonly property var servers: [].concat(...subscriptions.map(sub => sub.servers))
    readonly property var command: [Quickshell.env("SHINONOME_PYTHON") || "python3",
        Quickshell.shellPath("helpers/vpn.py")]

    onOpenedChanged: if (opened && !operation) request("list")
    function update(result) {
        if (result.active !== undefined) {
            active = result.active
            interrupted = !!result.interrupted
            available = result.available
            tun = result.tun
            competingTunnel = result.competingTunnel ?? ""
        }
        if (result.subscriptions !== undefined) {
            subscriptions = result.subscriptions
            initialized = true
        }
    }
    function notify(title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Shinonome VPN", "-i",
            Quickshell.shellPath("assets/vpn-shield.svg"), title, body])
    }
    function handleResponse(result) {
        const previous = active
        if (result.error) {
            error = result.error
            if (operation === "connect") notify("VPN connection failed", error)
            else if (operation === "disconnect") notify("VPN disconnect failed", error)
            return
        }
        update(result)
        if (operation === "connect" && result.active && !result.interrupted) {
            if (previous && previous !== active) notify("VPN server switched", "The new tunnel is active.")
            else notify("VPN connected", "The system tunnel is active.")
        } else if (operation === "disconnect" && result.active === "") {
            notify("VPN disconnected", "The system tunnel is closed.")
        }
    }
    function request(action, data) {
        if (operation) return false
        error = ""
        operation = action
        worker.payload = data ? JSON.stringify(data) + "\n" : ""
        worker.exec([...command, action])
        return true
    }
    function probe(id) {
        if (probing || rtt.running) return
        probing = id
        rtt.exec([...command, "probe"])
        probeDeadline.restart()
    }
    function probeResult(id, value) {
        latencies = Object.assign({}, latencies, {[id]: value})
        probing = ""
        probeDeadline.stop()
    }

    Process {
        id: worker
        property string payload: ""
        property bool answered: false
        stdinEnabled: true
        onStarted: {
            if (payload) write(payload)
            payload = ""
        }
        stdout: SplitParser {
            onRead: line => {
                try {
                    const result = JSON.parse(line)
                    worker.answered = true
                    root.handleResponse(result)
                } catch (_) {
                    root.handleResponse({error: "Could not read the VPN service response."})
                }
            }
        }
        onExited: {
            if (!answered && !root.error) root.handleResponse({error: "Could not run the VPN service."})
            answered = false
            payload = ""
            root.operation = ""
            if (root.opened) status.running = true
        }
    }
    Process {
        id: status
        command: [...root.command, "status"]
        stdout: SplitParser {
            onRead: line => {
                try { if (!root.operation) root.update(JSON.parse(line)) } catch (_) {}
            }
        }
    }
    Timer {
        interval: 3500
        running: root.opened
        repeat: true
        onTriggered: if (!root.operation && !status.running) status.running = true
    }
    Process {
        id: rtt
        stdinEnabled: true
        onStarted: write(JSON.stringify({id: root.probing}) + "\n")
        stdout: SplitParser {
            onRead: line => {
                try {
                    const result = JSON.parse(line)
                    if (result.id === root.probing) root.probeResult(result.id, result.latency)
                    else if (result.error && root.probing) {
                        root.error = result.error
                        root.probeResult(root.probing, -1)
                    }
                } catch (_) {}
            }
        }
        onExited: if (root.probing) root.probeResult(root.probing, -1)
    }
    Timer {
        id: probeDeadline
        interval: 20000
        onTriggered: rtt.running = false
    }
}
