pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property var pending: []
    property bool ready: false
    property int nextSequence: 0
    signal reply(var result)

    function request(action, data) {
        const message = Object.assign({action, sequence: ++nextSequence}, data || {})
        if (ready) worker.write(JSON.stringify(message) + "\n")
        else {
            pending = [...pending, message]
            worker.running = true
        }
        return message.sequence
    }
    Process {
        id: worker
        command: [Quickshell.env("SHINONOME_PYTHON") || "python3", Quickshell.shellPath("helpers/notes.py"),
            Quickshell.dataDir + "/notes"]
        stdinEnabled: true
        onStarted: {
            root.ready = true
            for (const message of root.pending) write(JSON.stringify(message) + "\n")
            root.pending = []
        }
        onExited: {
            root.ready = false
            root.reply({error: true})
        }
        stdout: SplitParser { onRead: line => root.reply(JSON.parse(line)) }
    }
}
