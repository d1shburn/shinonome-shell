pragma ComponentBehavior: Bound
import QtQuick
import "../services"

Column {
    id: stack

    required property var entries
    readonly property bool active: bannerRows.count > 0
    signal dismissed(int entryId)

    function reconcile() {
        for (const entry of entries) {
            let index = 0
            while (index < bannerRows.count && bannerRows.get(index).entryId !== entry.id) index++
            if (index === bannerRows.count) bannerRows.append({ entryId: entry.id })
        }
    }

    function recycle(entryId) {
        if (entries.some(entry => entry.id === entryId)) return
        for (let i = 0; i < bannerRows.count; i++) {
            if (bannerRows.get(i).entryId === entryId) {
                bannerRows.remove(i)
                return
            }
        }
    }

    onEntriesChanged: reconcile()
    Component.onCompleted: reconcile()
    ListModel { id: bannerRows }

    Repeater {
        model: bannerRows

        Item {
            id: row

            required property int entryId
            readonly property var entry: stack.entries.find(candidate => candidate.id === entryId) ?? null
            property var shown: null
            property bool mounted: false
            property real reveal: mounted && entry ? 1 : 0
            property real remaining: 1

            width: stack.width
            height: reveal * (card.height + 8)

            function resetTimer() {
                lifetime.stop()
                if (!entry || !mounted) return
                shown = entry
                remaining = 1
                if (entry.duration > 0) lifetime.start()
                updatePause()
            }

            function updatePause() {
                if (hover.hovered || card.dragging || card.expanded) {
                    if (lifetime.running && !lifetime.paused) lifetime.pause()
                } else if (lifetime.paused) lifetime.resume()
            }

            onEntryChanged: {
                resetTimer()
                if (!entry && reveal === 0) Qt.callLater(() => stack.recycle(entryId))
            }
            onRevealChanged: if (reveal === 0 && !entry) Qt.callLater(() => stack.recycle(entryId))
            Component.onCompleted: Qt.callLater(() => {
                mounted = true
                resetTimer()
            })

            Behavior on reveal {
                NumberAnimation {
                    duration: row.entry ? 180 : 150
                    easing.type: Easing.OutCubic
                }
            }

            NumberAnimation {
                id: lifetime
                target: row
                property: "remaining"
                from: 1; to: 0
                duration: row.shown?.duration ?? 5200
                onFinished: stack.dismissed(row.entryId)
            }

            NotificationCard {
                id: card
                y: -7 * (1 - row.reveal)
                width: row.width; height: implicitHeight
                entry: row.shown
                actions: Inbox.entries.find(notice => notice.id === row.entryId)?.actions ?? []
                banner: true
                timeRemaining: row.remaining
                reveal: row.reveal
                enabled: !!row.entry && row.reveal > 0
                onDismissed: Inbox.dismiss(Inbox.entries.find(notice => notice.id === row.entryId))
                onDraggingChanged: row.updatePause()
                onExpandedChanged: row.updatePause()
                HoverHandler {
                    id: hover
                    onHoveredChanged: row.updatePause()
                }
            }
        }
    }
}
