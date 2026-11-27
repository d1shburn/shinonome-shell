pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property var commands: ({
        poweroff: ["loginctl", "poweroff"],
        reboot: ["loginctl", "reboot"],
        logout: Compositor.logoutCommand,
        suspend: ["loginctl", "suspend"]
    })
    property bool busy: false
    property string error: ""
    signal succeeded()
    signal lockRequested()

    function run(action) {
        if (action === "lock") {
            lockRequested()
            return
        }
        if (busy || !Object.prototype.hasOwnProperty.call(commands, action)) return
        error = ""
        busy = true
        call.exec(commands[action])
        Qt.callLater(checkStartFailure)
    }

    Process {
        id: call
        stderr: StdioCollector { id: diagnostic }
        onRunningChanged: if (!running) Qt.callLater(root.checkStartFailure)
        onExited: code => {
            root.busy = false
            if (code === 0) {
                root.succeeded()
            } else {
                root.error = "Action failed. Check the session log."
                console.warn("Shinonome Shell power action:", diagnostic.text.trim())
            }
        }
    }
    function checkStartFailure() {
        if (busy && !call.running) {
            error = "Could not start the session command."
            busy = false
        }
    }
}
