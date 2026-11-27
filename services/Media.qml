pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

Singleton {
    id: root
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property string title: player?.trackTitle ?? ""
    readonly property string artist: player?.trackArtist ?? ""
    readonly property string artwork: player?.trackArtUrl ?? ""
    readonly property bool playing: player?.isPlaying ?? false
    readonly property string resource: String(player?.metadata["xesam:url"] ?? "")
    readonly property string embedded: String(player?.metadata["xesam:asText"] ?? "")
    readonly property string track: JSON.stringify([player?.dbusName, player?.uniqueId, artist, title])
    readonly property real duration: player?.lengthSupported ? player.length : 0
    readonly property real rate: player?.rate ?? 1
    readonly property bool hasTimeline: lines.length > 0 && !!player?.positionSupported
    readonly property var levels: spectrum.levels
    property int serial: 0
    property string lastQuery: ""
    property bool readerReady: false
    property var lines: []

    function readPosition() { return player?.positionSupported ? player.position : -1 }

    function lookup() {
        if (!player || !readerReady) return
        const query = JSON.stringify({serial, title, artist, url: resource, embedded, duration})
        if (lastQuery === query) return
        lastQuery = query
        reader.write(query + "\n")
    }
    onTrackChanged: {
        ++serial
        lines = []
        Qt.callLater(lookup)
    }
    onResourceChanged: Qt.callLater(lookup)
    onEmbeddedChanged: Qt.callLater(lookup)
    onDurationChanged: if (!lines.length) Qt.callLater(lookup)

    Process {
        id: reader
        command: [Quickshell.env("SHINONOME_PYTHON") || "python3", Quickshell.shellPath("helpers/lyrics.py")]
        stdinEnabled: true
        running: !!root.player
        onRunningChanged: if (!running) root.readerReady = false
        onStarted: {
            root.readerReady = true
            root.lastQuery = ""
            Qt.callLater(root.lookup)
        }
        stdout: SplitParser {
            onRead: line => {
                if (!line) return
                try {
                    const reply = JSON.parse(line)
                    if (reply.serial === root.serial) root.lines = reply.lines
                } catch (error) { console.warn("Shinonome Shell lyrics:", error.message) }
            }
        }
    }
    Spectrum {
        id: spectrum
        active: root.playing && !!SystemState.sink && !SystemState.audio?.muted
        sinkName: SystemState.sink?.name || ""
    }
}
