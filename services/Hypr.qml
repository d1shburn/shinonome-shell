pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland as HyprApi

Singleton {
    id: root
    readonly property var logoutCommand: ["hyprctl", "dispatch", "hl.dsp.exit()"]
    readonly property string focusedOutput: HyprApi.Hyprland.focusedMonitor?.name ?? ""
    readonly property var layouts: ["English", "Russian"]
    property string layoutName: ""
    readonly property string layoutLabel: {
        const name = layoutName.toLowerCase()
        if (name.includes("russian") || name.startsWith("ru")) return "RU"
        if (name.includes("english") || name.includes("us")) return "EN"
        return name ? name.slice(0, 2).toUpperCase() : "–"
    }

    function workspaceValues() {
        return HyprApi.Hyprland.workspaces?.values ?? []
    }
    function forOutput(output) {
        const monitor = HyprApi.Hyprland.monitors?.values?.find(item => item.name === output)
        const values = workspaceValues()
        const result = []
        for (let number = 1; number <= 9; ++number) {
            const workspace = values.find(item => item.id === number)
            result.push({
                id: workspace ?? { output, index: number },
                number,
                occupied: !!workspace && (workspace.toplevels?.values?.length ?? 0) > 0,
                active: monitor?.activeWorkspace?.id === number
            })
        }
        return result
    }
    function titleFor(output) {
        const monitor = HyprApi.Hyprland.monitors?.values?.find(item => item.name === output)
        const active = HyprApi.Hyprland.activeToplevel
        if (monitor?.focused && active) return active.title || active.appId || "Desktop"
        const levels = monitor?.activeWorkspace?.toplevels?.values ?? []
        return levels.length ? levels[levels.length - 1].title || levels[levels.length - 1].appId || "Desktop" : "Desktop"
    }
    function focus(id) {
        if (id?.activate) id.activate()
        else if (Number.isInteger(id?.index))
            Quickshell.execDetached(["hyprctl", "dispatch",
                "hl.dsp.focus({ workspace = " + String(id.index) + " })"])
    }
    function nextLayout() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
        layoutRefresh.restart()
    }
    function refreshLayout() {
        if (!layoutQuery.running) layoutQuery.running = true
    }
    Component.onCompleted: refreshLayout()
    Connections {
        target: HyprApi.Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") root.refreshLayout()
        }
    }
    Timer {
        id: layoutRefresh
        interval: 80
        onTriggered: root.refreshLayout()
    }
    Process {
        id: layoutQuery
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const devices = JSON.parse(text)
                    const keyboards = devices.keyboards ?? []
                    const keyboard = keyboards.find(item => item.main) ?? keyboards[0]
                    root.layoutName = keyboard?.active_keymap ?? ""
                } catch (error) { console.warn("Hyprland keyboard layout:", error.message) }
            }
        }
    }
}
