pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property bool selecting: false
    property string outputName: ""
    property string previewColor: "#000000"
    property string lastColor: ""
    property point pendingPoint: Qt.point(0, 0)

    function begin(output) {
        outputName = output
        previewColor = "#000000"
        selecting = true
    }
    function cancel() { selecting = false }
    function sample(x, y) {
        pendingPoint = Qt.point(x, y)
        sampleDelay.restart()
    }
    function pick(x, y) {
        selecting = false
        finalSampler.exec([Quickshell.shellPath("helpers/screenshot.sh"), "color-sample",
            Math.round(x) + "," + Math.round(y) + " 1x1"])
    }
    function accept(color) {
        if (!/^#[0-9A-F]{6}$/i.test(color)) return
        lastColor = color.toUpperCase()
        Quickshell.execDetached(["wl-copy", "--type", "text/plain", lastColor])
        Quickshell.execDetached(["notify-send", "-a", "Color Picker", "-i", "color-picker",
            "Color copied", lastColor])
    }

    Timer {
        id: sampleDelay; interval: 65
        onTriggered: if (!hoverSampler.running && root.selecting)
            hoverSampler.exec([Quickshell.shellPath("helpers/screenshot.sh"), "color-sample",
                Math.round(root.pendingPoint.x) + "," + Math.round(root.pendingPoint.y) + " 1x1"])
    }
    Process {
        id: hoverSampler
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim()
                if (result.startsWith("COLOR:")) root.previewColor = result.slice(6)
            }
        }
        stderr: StdioCollector {}
    }
    Process {
        id: finalSampler
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim()
                if (result.startsWith("COLOR:")) root.accept(result.slice(6))
                else Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Color Picker", "-i", "color-picker",
                    "Could not pick color", result.startsWith("ERROR:") ? result.slice(6) : "Sampling failed"])
            }
        }
        stderr: StdioCollector {}
    }
}
