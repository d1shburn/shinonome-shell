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
    property bool active: visible
    property bool lyricRows: false
    readonly property real rowHeight: height / 3
    property real rowOffset: (Math.max(0, cueIndex) - 1) * rowHeight
    property bool animateRows: false
    readonly property real budget: Math.max(1, width - 2)
    readonly property string metadata: [track, artist].map(value => value.replace(/\s+/g, " ").trim())
        .filter(Boolean).join(" · ") || playerName.replace(/\s+/g, " ").trim() || "No media"
    property var cues: []
    property int cueIndex: -1
    property string shownText: ""
    property string sungText: ""
    property string outgoingText: ""
    property string outgoingSungText: ""
    property real blend: 1

    clip: true

    TextMetrics {
        id: metrics
        font.family: Theme.family
        font.pixelSize: root.fontSize
        font.weight: Font.Medium
        font.hintingPreference: Font.PreferVerticalHinting
        renderType: Text.NativeRendering
    }

    function rebuild() {
        animateRows = false
        cueIndex = -1
        cues = active ? buildCues(Media.lyricTimeline) : []
        refreshCue(Media.lyricPosition)
    }

    function buildCues(lines) {
        const result = []
        for (const [start, text, timings] of lines) {
            const pattern = /\S+/g
            const words = []
            let word
            while ((word = pattern.exec(text)) !== null) words.push(word)
            let first = 0
            let timing = 0
            while (first < words.length) {
                let last = first
                let phrase = words[first][0]
                while (last + 1 < words.length && (lyricRows || last - first < 2)) {
                    const candidate = phrase + " " + words[last + 1][0]
                    metrics.text = candidate
                    if (metrics.advanceWidth > budget) break
                    phrase = candidate
                    last++
                }
                const offset = words[first].index
                const end = words[last].index + words[last][0].length
                while (timing + 1 < timings.length && timings[timing][3] <= offset) timing++
                const spans = []
                const firstSpan = timings[timing]
                const startTime = firstSpan ? Math.max(start, firstSpan[0]) : start
                const firstEnd = firstSpan?.[1] ?? timings[timing + 1]?.[0] ?? startTime
                const split = firstSpan ? Math.max(0, offset - firstSpan[2]) / Math.max(1, firstSpan[3] - firstSpan[2]) : 0
                const cueTime = startTime + split * Math.max(0, firstEnd - startTime)
                for (let i = timing; i < timings.length && timings[i][2] < end; i++) {
                    const word = timings[i]
                    const length = text.slice(offset, Math.min(end, word[3])).replace(/\s+/g, " ").length
                    spans.push([Math.max(cueTime, word[0]), length])
                }
                result.push([cueTime, phrase, spans])
                first = last + 1
            }
        }
        return result.sort((a, b) => a[0] - b[0])
    }

    function refreshCue(position) {
        let begin = 0, end = cues.length
        while (begin < end) {
            const mid = (begin + end) >>> 1
            if (cues[mid][0] <= position) begin = mid + 1
            else end = mid
        }
        const index = begin - 1
        const cue = cues[index]
        if (cueIndex !== index) {
            animateRows = cueIndex >= 0 && index >= 0 && Math.abs(cueIndex - index) === 1
            fade.stop()
            outgoingText = !lyricRows && cueIndex >= 0 && index >= 0 ? shownText : ""
            outgoingSungText = outgoingText ? sungText : ""
            shownText = cue?.[1] ?? ""
            cueIndex = index
            blend = outgoingText ? 0 : 1
            if (blend === 0) fade.start()
        }
        let length = 0
        for (const word of cue?.[2] ?? []) {
            if (word[0] > position) break
            length = word[1]
        }
        sungText = shownText.slice(0, length)
    }

    onBudgetChanged: Qt.callLater(rebuild)
    onFontSizeChanged: Qt.callLater(rebuild)
    onActiveChanged: Qt.callLater(rebuild)
    Component.onCompleted: Qt.callLater(rebuild)
    Connections {
        target: Media
        enabled: root.active
        function onLyricTimelineChanged() { root.rebuild() }
        function onLyricPositionChanged() { root.refreshCue(Media.lyricPosition) }
    }

    NumberAnimation {
        id: fade
        target: root; property: "blend"; to: 1
        duration: 205; easing.type: Easing.InOutCubic
        onFinished: root.outgoingText = ""
    }

    component Metadata: Label {
        height: root.height
        font.pixelSize: root.fontSize
        elide: Text.ElideNone
        color: root.textColor
    }

    component Lyric: Item {
        id: line
        required property string text
        required property string sung
        property color pendingColor: Theme.muted
        property color sungColor: root.textColor
        width: root.width
        height: root.height

        Label {
            id: words
            width: implicitWidth
            height: line.height
            text: line.text
            font.pixelSize: root.fontSize
            elide: Text.ElideNone
            color: line.pendingColor
            transform: Scale { xScale: Math.min(1, line.width / Math.max(1, words.width)) }

            TextMetrics {
                id: sungWidth
                font: words.font
                renderType: words.renderType
                text: line.sung
            }
            Item {
                width: Math.min(words.width, sungWidth.advanceWidth)
                height: words.height
                clip: true
                visible: width > 0
                x: words.effectiveHorizontalAlignment === Text.AlignRight ? words.width - width : 0
                Label {
                    x: -parent.x
                    width: words.width
                    height: words.height
                    text: words.text
                    font: words.font
                    elide: Text.ElideNone
                    color: line.sungColor
                }
            }
        }
    }

    Lyric {
        visible: !root.lyricRows && root.cueIndex >= 0 && text.length > 0
        text: root.outgoingText
        sung: root.outgoingSungText
        y: -height * 0.5 * root.blend
        opacity: 1 - root.blend
    }
    Lyric {
        visible: !root.lyricRows && root.cueIndex >= 0
        text: root.shownText
        sung: root.sungText
        y: height * 0.5 * (1 - root.blend)
        opacity: root.blend
    }
    ListView {
        id: lyrics
        anchors.fill: parent
        visible: root.lyricRows && root.cueIndex >= 0
        model: root.lyricRows ? root.cues : []
        interactive: false
        contentY: root.rowOffset
        header: Item { width: root.width; height: root.rowHeight }
        footer: Item { width: root.width; height: root.rowHeight }
        delegate: Lyric {
            required property int index
            required property var modelData
            readonly property bool current: index === root.cueIndex
            height: root.rowHeight
            text: modelData[1]
            sung: current ? root.sungText : ""
            pendingColor: current ? root.textColor : Theme.muted
            sungColor: Theme.primary
            opacity: 1 - 0.53 * Math.min(1, Math.abs(y - lyrics.contentY - height) / height)
        }
    }
    Behavior on rowOffset {
        enabled: root.lyricRows && root.animateRows
        NumberAnimation { duration: 205; easing.type: Easing.InOutCubic }
    }
    Label {
        anchors.fill: parent
        visible: root.active && root.lyricRows && root.cues.length === 0
        text: "No lyrics available"
        color: Theme.muted
        font.pixelSize: root.fontSize
    }
    Row {
        id: strip
        spacing: 24
        visible: root.active && !root.lyricRows && root.cueIndex < 0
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

        Metadata {
            id: metadataLabel
            width: implicitWidth
            text: root.metadata
            onTextChanged: Qt.callLater(strip.resetScroll)
        }
        Metadata {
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
