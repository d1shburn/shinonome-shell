pragma Singleton
import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    signal actionCompleted(string action)
    property bool recording: false
    property bool launchingRecording: false
    property int recordingSeconds: 0
    property string recordingPath: ""
    property bool selecting: false
    property bool capturing: false
    property bool busy: false
    property string outputName: ""
    property string pendingMode: ""
    property string pendingValue: ""
    property string previewPath: ""
    property string message: ""
    property bool success: false
    property string operation: ""

    function userDirectory(location) {
        return decodeURIComponent(StandardPaths.writableLocation(location).toString().replace(/^file:\/\//, ""))
    }

    function beginArea(output) {
        outputName = output
        message = "Drag to select an area"
        selecting = true
    }
    function cancelSelection() {
        selecting = false
        message = ""
    }
    function capture(mode, output, value) {
        selecting = false
        capturing = true
        busy = true
        success = false
        message = "Capturing…"
        pendingMode = mode
        pendingValue = value || output
        captureDelay.restart()
    }
    function copy() { runAction("copy") }
    function save() { runAction("save") }
    function startRecording(output, audioMode) {
        if (recording || launchingRecording) return
        launchingRecording = true
        recordingSeconds = 0
        recordingProcess.exec([Quickshell.shellPath("helpers/screenshot.sh"), "record-start", output,
            audioMode || "none", userDirectory(StandardPaths.MoviesLocation)])
    }
    function stopRecording() {
        if (!recording) return
        Quickshell.execDetached([Quickshell.shellPath("helpers/screenshot.sh"), "record-stop"])
    }
    function runAction(action) {
        if (!previewPath || worker.running) return
        busy = true
        success = false
        operation = action
        message = action === "copy" ? "Copying…" : "Saving…"
        const command = [Quickshell.shellPath("helpers/screenshot.sh"), action, previewPath]
        if (action === "save") command.push(userDirectory(StandardPaths.PicturesLocation))
        worker.exec(command)
    }
    function reset() {
        selecting = false
        capturing = false
        busy = false
        previewPath = ""
        message = ""
        success = false
    }

    Timer {
        id: captureDelay
        interval: 170
        onTriggered: worker.exec([Quickshell.shellPath("helpers/screenshot.sh"), "capture",
            root.pendingMode, root.pendingValue])
    }
    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim()
                if (result.startsWith("ERROR:")) {
                    root.message = result.slice(6)
                    root.success = false
                } else if (result.startsWith("COPIED:")) {
                    root.message = "Copied to clipboard"
                    root.success = true
                    Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-i", "camera-photo",
                        "Copied to clipboard", "The screenshot is ready to paste"])
                    root.actionCompleted("copy")
                    actionReset.restart()
                } else if (result.startsWith("SAVED:")) {
                    root.message = "Saved to Pictures/Screenshots"
                    root.success = true
                    Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-i", "camera-photo",
                        "Screenshot saved", result.slice(6)])
                    root.actionCompleted("save")
                    actionReset.restart()
                } else if (result) {
                    root.previewPath = result
                    root.message = ""
                    root.success = true
                }
            }
        }
        stderr: StdioCollector {}
        onExited: code => {
            root.capturing = false
            root.busy = false
            if (code !== 0 && !root.message.startsWith("Install")) {
                root.message = root.message === "Capturing…" ? "Screenshot failed" : root.message
                root.success = false
            }
        }
    }
    Timer { id: actionReset; interval: 180; onTriggered: root.reset() }
    Timer {
        interval: 1000; repeat: true; running: root.recording
        onTriggered: root.recordingSeconds++
    }
    Process {
        id: recordingProcess
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("RECORDING:")) {
                    root.recordingPath = line.slice(10)
                    root.launchingRecording = false
                    root.recording = true
                    Quickshell.execDetached(["notify-send", "-a", "Recorder", "-i", "camera-video",
                        "Recording started", "Open the Capture menu to stop recording"])
                } else if (line.startsWith("FINISHED:")) {
                    root.recordingPath = line.slice(9)
                } else if (line.startsWith("ERROR:")) {
                    root.launchingRecording = false
                    root.message = line.slice(6)
                    Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Recorder", "-i", "camera-video",
                        "Recording failed", root.message])
                }
            }
        }
        stderr: StdioCollector {}
        onExited: code => {
            const wasRecording = root.recording
            root.launchingRecording = false
            root.recording = false
            if (wasRecording) Quickshell.execDetached(["notify-send", "-a", "Recorder", "-i", "camera-video",
                "Recording saved", root.recordingPath])
        }
    }
}
