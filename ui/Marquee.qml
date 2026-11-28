pragma ComponentBehavior: Bound
import QtQuick
import "../services"

Item {
    id: root
    required property string artist
    required property string track
    required property string playerName
    property int fontSize: 13
    property color textColor: Theme.mediaText
    readonly property real budget: Math.max(1, width - 2)
    readonly property string metadata: [track, artist].map(value => value.replace(/\s+/g, " ").trim())
        .filter(Boolean).join(" · ") || playerName.replace(/\s+/g, " ").trim() || "No media"
    property var cues: []
    readonly property string caption: cues[cueIndex]?.[1] ?? ""
    property int cueIndex: -1
    property string shownText: ""
    property string outgoingText: ""
    property real blend: 1
    clip: true

    TextMetrics {
        id: metrics
        font: incoming.font
        renderType: Text.NativeRendering
    }

    function fits(text, limit) {
        metrics.text = text
        return metrics.advanceWidth <= limit
    }
    function paginate(text, limit) {
        const words = /\S+/g
        const pages = []
        let chunk = "", offset = 0, count = 0, match
        function flush() {
            if (chunk) pages.push({text: chunk, offset})
            chunk = ""
            count = 0
        }
        while ((match = words.exec(text)) !== null) {
            const word = match[0]
            const candidate = chunk ? chunk + " " + word : word
            if (count >= 3 || !fits(candidate, limit)) flush()
            if (fits(word, limit)) {
                if (!chunk) offset = match.index
                chunk += (count ? " " : "") + word
                count++
                continue
            }

            // Split unbroken words without dividing a Unicode surrogate pair.
            let start = match.index
            for (const character of word) {
                if (chunk && !fits(chunk + character, limit)) {
                    flush()
                    offset = start
                }
                if (!chunk) offset = start
                chunk += character
                start += character.length
            }
            flush()
        }
        flush()
        return pages
    }

    function buildCues(limit, lines, duration) {
        const result = []
        for (let row = 0; row < lines.length; row++) {
            const [start, end, text, words] = lines[row]
            const parts = paginate(text, limit)
            if (!parts.length) continue
            let nextRow = row + 1
            while (nextRow < lines.length && lines[nextRow][0] <= start) nextRow++
            const boundary = Math.min(end > start ? end : Infinity, lines[nextRow]?.[0] ?? Infinity,
                duration > start ? duration : Infinity)
            const stop = Number.isFinite(boundary) ? boundary : start + Math.max(2, parts.length * 1.4)
            const times = []
            let wordIndex = 0
            for (let i = 0; i < parts.length; i++) {
                const offset = parts[i].offset
                while (wordIndex + 1 < words.length && words[wordIndex + 1][2] <= offset) wordIndex++
                const word = words[wordIndex]
                const spacing = Math.min(1.65, (stop - start) / parts.length)
                const fraction = word ? Math.max(0, offset - word[2]) / Math.max(1, word[3] - word[2]) : 0
                times.push(word ? Math.max(start, word[0]) + fraction * Math.max(0, (word[1] || 0) - word[0])
                    : start + i * spacing)
            }
            // Equal source timestamps still need separate readable fragments.
            for (let i = 0; i < times.length;) {
                let next = i + 1
                while (next < times.length && times[next] <= times[i]) next++
                const interval = (Math.max(times[i], times[next] ?? stop) - times[i]) / (next - i)
                for (let j = i; j < next; j++) result.push([times[i] + (j - i) * interval, parts[j].text, stop])
                i = next
            }
        }
        result.sort((a, b) => a[0] - b[0])
        for (let i = 0; i < result.length;) {
            let next = i + 1
            while (next < result.length && result[next][0] === result[i][0]) next++
            if (next - i > 1) {
                const stop = result[next]?.[0] ?? result[i][2]
                const spacing = Math.max(0, stop - result[i][0]) / (next - i)
                for (let j = i + 1; j < next; j++) result[j][0] += (j - i) * spacing
            }
            i = next
        }
        return result
    }

    function rebuild() {
        cues = Media.hasTimeline && visible ? buildCues(budget, Media.lines, Media.duration) : []
        refreshCue()
    }
    function refreshCue() {
        const t = Media.readPosition()
        let begin = 0, end = cues.length
        while (begin < end) {
            const mid = (begin + end) >>> 1
            if (cues[mid][0] <= t) begin = mid + 1
            else end = mid
        }
        cueIndex = begin - 1
        cueTimer.stop()
        const next = cues[begin]?.[0]
        if (visible && Media.playing && Media.rate > 0 && t >= 0 && next > t) {
            cueTimer.interval = Math.max(1, Math.min(2147483647, Math.ceil((next - t) * 1000 / Media.rate)))
            cueTimer.start()
        }
    }
    function present() {
        if (caption === shownText) return
        fade.stop()
        outgoingText = visible ? shownText : ""
        shownText = caption
        blend = visible && outgoingText ? 0 : 1
        if (blend === 0) fade.start()
    }
    onCaptionChanged: Qt.callLater(present)
    onBudgetChanged: Qt.callLater(rebuild)
    onVisibleChanged: Qt.callLater(rebuild)
    Component.onCompleted: Qt.callLater(rebuild)
    Connections {
        target: Media
        function onLinesChanged() { Qt.callLater(root.rebuild) }
        function onDurationChanged() { Qt.callLater(root.rebuild) }
        function onHasTimelineChanged() { Qt.callLater(root.rebuild) }
        function onPlayingChanged() { root.refreshCue() }
        function onRateChanged() { root.refreshCue() }
    }

    Connections {
        target: Media.player
        function onPositionChanged() { root.refreshCue() }
    }
    Timer { id: cueTimer; onTriggered: root.refreshCue() }
    NumberAnimation {
        id: fade
        target: root; property: "blend"; to: 1
        duration: 205; easing.type: Easing.InOutCubic
        onFinished: root.outgoingText = ""
    }

    component Caption: Label {
        width: root.width; height: root.height
        font.pixelSize: root.fontSize
        elide: Text.ElideNone
        color: root.textColor
    }
    Item {
        anchors.fill: parent
        visible: root.caption.length > 0
        Caption {
            text: root.outgoingText
            visible: text.length > 0
            y: -root.height * 0.5 * root.blend
            opacity: 1 - root.blend
        }
        Caption {
            id: incoming
            text: root.shownText
            y: root.height * 0.5 * (1 - root.blend)
            opacity: root.blend
        }
    }
    Row {
        id: strip
        spacing: 24
        visible: root.caption.length === 0
        readonly property bool overflows: metadataLabel.width > root.width
        readonly property real travel: metadataLabel.width + spacing

        function resetScroll() {
            scroll.stop()
            x = 0
            if (visible && overflows) scroll.start()
        }

        onVisibleChanged: Qt.callLater(resetScroll)
        onOverflowsChanged: Qt.callLater(resetScroll)
        onTravelChanged: Qt.callLater(resetScroll)

        Caption {
            id: metadataLabel
            width: implicitWidth
            text: root.metadata
            onTextChanged: Qt.callLater(strip.resetScroll)
        }
        Caption {
            visible: strip.overflows
            width: metadataLabel.width
            text: metadataLabel.text
        }
        SequentialAnimation {
            id: scroll
            loops: Animation.Infinite
            PauseAnimation { duration: 1000 }
            NumberAnimation {
                target: strip; property: "x"
                from: 0; to: -strip.travel
                duration: Math.round(strip.travel * 1000 / 36)
            }
            PropertyAction { target: strip; property: "x"; value: 0 }
        }
    }
}
