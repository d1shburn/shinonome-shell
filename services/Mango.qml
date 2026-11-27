pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property var logoutCommand: ["mmsg", "dispatch", "quit"]
    property var monitors: []
    property var clients: []
    readonly property var activeMonitor: monitors.find(monitor => monitor.active)
    readonly property string focusedOutput: activeMonitor?.name ?? ""
    readonly property var layouts: ["English", "Russian"]
    readonly property string layoutName: activeMonitor?.keyboardlayout ?? ""
    readonly property string layoutLabel: {
        const name = layoutName.toLowerCase()
        if (name.startsWith("ru")) return "RU"
        if (name.startsWith("us") || name.startsWith("en")) return "EN"
        return name ? name.slice(0, 2).toUpperCase() : "–"
    }

    function forOutput(output) {
        const monitor = monitors.find(item => item.name === output)
        if (!monitor || !Array.isArray(monitor.tags)) return []
        return monitor.tags.map(tag => ({
            id: { output, index: tag.index },
            number: tag.index,
            occupied: tag.client_count > 0,
            active: !!tag.is_active
        }))
    }
    function titleFor(output) {
        const own = clients.filter(client => client.monitor === output)
        const client = own.find(item => item.is_focused) ?? own.find(item => item.is_visible)
        return client?.title || client?.appid || "Desktop"
    }
    function focus(id) {
        if (!id?.output || !Number.isInteger(id.index)) return
        if (id.output === focusedOutput) {
            Quickshell.execDetached(["mmsg", "dispatch", "view," + id.index])
        } else {
            Quickshell.execDetached(["sh", "-c", 'mmsg dispatch "focusmon,$1" && exec mmsg dispatch "view,$2"',
                "mango-tag", id.output, String(id.index)])
        }
    }
    function nextLayout() {
        Quickshell.execDetached(["mmsg", "dispatch", "switch_keyboard_layout"])
    }

    component Feed: Process {
        id: feed
        required property string target
        signal snapshot(var value)
        running: true
        command: ["mmsg", "watch", target]
        stdout: SplitParser {
            onRead: line => {
                try { feed.snapshot(JSON.parse(line)) }
                catch (error) { console.warn("Mango IPC:", error.message) }
            }
        }
        onExited: retry.restart()
        property Timer reconnect: Timer { id: retry; interval: 2000; onTriggered: feed.running = true }
    }
    Feed {
        target: "all-monitors"
        onSnapshot: value => { if (Array.isArray(value.monitors)) root.monitors = value.monitors }
    }
    Feed {
        target: "all-clients"
        onSnapshot: value => { if (Array.isArray(value.clients)) root.clients = value.clients }
    }
}
