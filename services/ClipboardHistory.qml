pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var entries: []
    property int nextId: 1

    function captureCurrent() {
        if (!watcher.running) remember(Quickshell.clipboardText)
    }

    function remember(value) {
        if (!value || !value.trim() || value.length > 262144) return
        const existing = entries.find(entry => entry.text === value)
        if (existing && entries[0] === existing) return
        const entry = existing ?? { id: nextId++, text: value, pinned: false }
        const ordered = [entry, ...entries.filter(item => item.id !== entry.id)]
        entries = [...ordered.filter(item => item.pinned), ...ordered.filter(item => !item.pinned).slice(0, 36)]
    }

    function restore(entry) {
        if (entry) Quickshell.clipboardText = entry.text
    }

    function remove(entry) {
        if (entry) entries = entries.filter(item => item.id !== entry.id)
    }

    function togglePin(entry) {
        if (!entry) return
        const items = entries.map(item => item.id === entry.id ? Object.assign({}, item, { pinned: !item.pinned }) : item)
        entries = [...items.filter(item => item.pinned), ...items.filter(item => !item.pinned)]
    }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() { root.captureCurrent() }
    }

    // The Wayland data-control watcher covers copies while the shell is unfocused.
    Process {
        id: watcher
        command: ["wl-paste", "--type", "text", "--watch", Quickshell.env("SHINONOME_PYTHON") || "python3",
            Quickshell.shellPath("helpers/clipboard_event.py")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try { root.remember(JSON.parse(line)) }
                catch (error) { console.warn("Clipboard event:", error.message) }
            }
        }
    }
}
