pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var notes: []
    property bool ready: false
    property string error: ""
    property var requestedNote: null
    signal openRequested()
    signal created(string id)
    readonly property var days: {
        const index = new Map()
        for (const note of notes) index.set(note.day, [...(index.get(note.day) || []), note])
        return index
    }

    function dayKey(date) { return Qt.formatDate(date, "yyyy-MM-dd") }
    function send(request) { if (ready) worker.write(JSON.stringify(request) + "\n") }
    function create(day) { send({action: "create", day}) }
    function edit(id, patch) { send(Object.assign({action: "update", id}, patch)) }
    function remove(id) { send({action: "remove", id}) }

    Process {
        id: worker
        command: [Quickshell.env("SHINONOME_PYTHON") || "python3", Quickshell.shellPath("helpers/calendar_notes.py"),
            Quickshell.dataDir + "/calendar-notes.json"]
        stdinEnabled: true
        running: true
        onExited: {
            root.ready = false
            if (!root.error) root.error = "Calendar storage is unavailable"
        }
        stdout: SplitParser {
            onRead: line => {
                const reply = JSON.parse(line)
                if (reply.error) root.error = "Could not load or save calendar data"
                if (reply.notes) {
                    root.notes = reply.notes
                    root.ready = true
                }
                if (reply.created) root.created(reply.created)
                if (reply.open) {
                    root.requestedNote = reply.open
                    root.openRequested()
                }
            }
        }
    }
}
