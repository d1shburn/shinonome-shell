import QtQuick
import Quickshell
import Quickshell.Io

// One shared FFT stream. Each column always represents the same frequency band.
Scope {
    id: root
    required property bool active
    required property string sinkName
    readonly property var silence: [0,0,0,0,0,0,0,0]
    property var levels: silence
    property double lastFrame: 0

    function frame(line) {
        const fields = line.trim().split(";")
        if (fields[fields.length - 1] === "") fields.pop()
        if (fields.length !== silence.length || !active) return
        const now = Date.now()
        const dt = lastFrame ? Math.max(1, Math.min(150, now - lastFrame)) : 33
        lastFrame = now
        const next = fields.map((field, i) => {
            const v = Number(field)
            const target = Number.isFinite(v) && v > 8 ? Math.min(1, v / 1000) : 0
            const previous = levels[i]
            const tau = target > previous ? 36 : 155
            const value = previous + (target - previous) * (1 - Math.exp(-dt / tau))
            return value < 0.005 ? 0 : value
        })
        if (next.some((n, i) => n !== levels[i])) levels = next
    }
    function reset() {
        retry.stop()
        stream.running = false
        levels = silence
        lastFrame = 0
        if (active && sinkName) retry.restart()
    }
    onActiveChanged: Qt.callLater(reset)
    onSinkNameChanged: Qt.callLater(reset)
    Component.onCompleted: Qt.callLater(reset)
    Process {
        id: stream
        command: ["cava", "-p", Quickshell.shellPath("helpers/spectrum.conf")]
        stdout: SplitParser { onRead: line => root.frame(line) }
        onExited: {
            root.levels = root.silence
            root.lastFrame = 0
            if (root.active && root.sinkName && !retry.running) {
                retry.interval = 1800
                retry.start()
            }
        }
    }
    Timer {
        id: retry
        interval: 100
        onTriggered: {
            interval = 100
            if (root.active && root.sinkName) stream.running = true
        }
    }
}
