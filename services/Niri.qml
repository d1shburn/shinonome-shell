pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string name: "Niri"
    readonly property var logoutCommand: ["niri", "msg", "action", "quit", "--skip-confirmation"]
    readonly property string focusedOutput: {
        const workspaceId = windows[focusedId]?.workspace_id
        return workspaces.find(workspace => workspace.id === workspaceId)?.output
            || workspaces.find(workspace => workspace.is_focused)?.output || ""
    }
    readonly property string socketPath: Quickshell.env("NIRI_SOCKET")
    property var workspaces: []
    property var windows: ({})
    property var focusedId: null
    property var layouts: []
    property int layoutIndex: 0
    readonly property string layoutName: layouts[layoutIndex] || ""
    // Native xkb layout names, as advertised by Niri.
    readonly property string layoutLabel: {
        const name = layoutName.split(" (")[0]
        const codes = {English:"EN", Russian:"RU", German:"DE", French:"FR", Spanish:"ES",
            Italian:"IT", Portuguese:"PT", Ukrainian:"UA", Polish:"PL", Japanese:"JP"}
        return codes[name] || name.slice(0, 2).toUpperCase() || "–"
    }

    function forOutput(output) {
        return workspaces.filter(w => w.output === output).sort((a, b) => a.idx - b.idx).map(w => ({
            id: w.id, number: w.idx, active: w.is_active, occupied: w.active_window_id != null
        }))
    }
    function titleFor(output) {
        const space = workspaces.find(w => w.output === output && w.is_active)
        const win = windows[focusedId]
        const current = win && win.workspace_id === space?.id ? win : windows[space?.active_window_id]
        return current?.title || current?.app_id || "Desktop"
    }
    function clear() {
        workspaces = []; windows = ({}); focusedId = null; layouts = []; layoutIndex = 0
    }
    function consume(event) {
        if (event.WorkspacesChanged) {
            workspaces = event.WorkspacesChanged.workspaces
        } else if (event.WorkspaceActivated) {
            const {id, focused} = event.WorkspaceActivated
            const target = workspaces.find(w => w.id === id)
            if (target) workspaces = workspaces.map(w => {
                if (!focused && w.output !== target.output) return w
                return Object.assign({}, w, {
                    is_active: w.output === target.output ? w.id === id : w.is_active,
                    is_focused: focused ? w.id === id : w.is_focused
                })
            })
        } else if (event.WorkspaceActiveWindowChanged) {
            const e = event.WorkspaceActiveWindowChanged
            workspaces = workspaces.map(w => w.id === e.workspace_id ?
                Object.assign({}, w, {active_window_id: e.active_window_id}) : w)
        } else if (event.WindowsChanged) {
            const next = {}
            let focus = null
            for (const win of event.WindowsChanged.windows) {
                next[win.id] = win
                if (win.is_focused) focus = win.id
            }
            windows = next; focusedId = focus
        } else if (event.WindowOpenedOrChanged) {
            const win = event.WindowOpenedOrChanged.window
            const next = Object.assign({}, windows)
            next[win.id] = win
            windows = next
            if (win.is_focused) focusedId = win.id
        } else if (event.WindowClosed) {
            const id = event.WindowClosed.id
            const next = Object.assign({}, windows)
            delete next[id]
            windows = next
            if (focusedId === id) focusedId = null
        } else if (event.WindowFocusChanged) {
            focusedId = event.WindowFocusChanged.id
        } else if (event.KeyboardLayoutsChanged) {
            const kb = event.KeyboardLayoutsChanged.keyboard_layouts
            layouts = kb.names; layoutIndex = kb.current_idx
        } else if (event.KeyboardLayoutSwitched) {
            layoutIndex = event.KeyboardLayoutSwitched.idx
        }
    }

    Socket {
        id: events
        path: root.socketPath
        onConnectionStateChanged: {
            if (connected) {
                retry.stop()
                write('"EventStream"\n')
                flush()
            } else {
                root.clear()
                retry.restart()
            }
        }
        parser: SplitParser {
            onRead: line => {
                if (line.trim()) {
                    try { root.consume(JSON.parse(line)) }
                    catch (error) { console.warn("Shinonome Shell Niri event:", error.message) }
                }
            }
        }
        onError: retry.restart()
    }
    Timer {
        id: retry
        interval: 3000
        onTriggered: if (root.socketPath && !events.connected) events.connected = true
    }
    Component.onCompleted: if (socketPath) events.connected = true

    function focus(id) {
        if (events.connected) actionRequest.createObject(root, {workspaceId: id})
    }
    // An ID is unambiguous even across outputs or after workspace renumbering.
    Component {
        id: actionRequest
        Socket {
            id: request
            required property var workspaceId
            path: root.socketPath
            Component.onCompleted: connected = true
            onConnectionStateChanged: if (connected) {
                write(JSON.stringify({Action: {FocusWorkspace: {reference: {Id: workspaceId}}}}) + "\n")
                flush()
            }
            parser: SplitParser {
                onRead: line => {
                    if (line.includes('"Err"')) console.warn("Shinonome Shell workspace:", line)
                    request.destroy()
                }
            }
            onError: request.destroy()
            property Timer deadline: Timer { interval: 2000; running: true; onTriggered: request.destroy() }
        }
    }
    function focusWindow(id) {
        if (events.connected) Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)])
    }
    function nextLayout() {
        if (layouts.length > 1) Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"])
    }
}
