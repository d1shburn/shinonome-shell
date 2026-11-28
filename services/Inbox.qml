pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

Singleton {
    id: root

    readonly property bool requested: Quickshell.env("SHINONOME_NOTIFICATIONS") === "1"
    readonly property bool receiving: !!server.item
    readonly property bool paused: state.paused
    readonly property var entries: receiving ? [...server.item.trackedNotifications.values].reverse() : []
    property string unavailableReason: ""
    property bool showingInbox: false
    property var banners: []
    property var removingIds: []
    onShowingInboxChanged: if (showingInbox) clearBanners()
    onEntriesChanged: if (receiving) {
        const ids = entries.map(entry => entry.id)
        const withdrawn = banners.filter(entry => !ids.includes(entry.id))
        if (withdrawn.length) removeBanners(withdrawn.map(entry => entry.id))
    }

    PersistentProperties {
        id: state
        reloadableId: "shinonome-inbox"
        property bool leaseGranted: false
        property bool paused: false
    }

    // Quickshell retries registration after another daemon releases the name.
    // Instantiate its server only after explicit opt-in and an unowned bus name.
    Process {
        running: root.requested && !state.leaseGranted
        command: [Quickshell.env("SHINONOME_PYTHON") || "python3", Quickshell.shellPath("helpers/control_center.py"), "notification-owner"]
        stdout: SplitParser {
            onRead: line => {
                const result = JSON.parse(line)
                state.leaseGranted = result.available === true
                root.unavailableReason = result.error || (result.available ? "" : "Another daemon owns desktop notifications.")
            }
        }
        onExited: code => {
            if (code !== 0 && !root.unavailableReason)
                root.unavailableReason = "Could not check the notification service."
        }
    }
    Loader {
        id: server
        active: root.requested && state.leaseGranted
        sourceComponent: NotificationServer {
            keepOnReload: true
            persistenceSupported: true
            actionsSupported: true
            imageSupported: true
            onNotification: notice => {
                notice.tracked = true
                if (!notice.lastGeneration) root.announce(notice)
            }
        }
    }

    function togglePause() {
        if (!receiving) return
        state.paused = !state.paused
        if (paused) clearBanners()
    }

    function dismiss(entry) {
        if (!entry || removingIds.includes(entry.id)) return
        removingIds = [...removingIds, entry.id]
        if (!removalDelay.running) removalDelay.start()
    }

    function clear() {
        removingIds = entries.map(entry => entry.id)
        if (removingIds.length && !removalDelay.running) removalDelay.start()
    }

    Timer {
        id: removalDelay
        interval: 170
        onTriggered: {
            const ids = root.removingIds
            if (root.receiving) {
                for (const entry of root.entries)
                    if (ids.includes(entry.id) && entry.tracked) entry.dismiss()
            }
            root.removeBanners(ids)
            root.removingIds = []
        }
    }

    readonly property var papirusPaths: new Map()
    function papirusIcon(name) {
        if (!papirusPaths.has(name)) {
            if (papirusPaths.size >= 128) papirusPaths.delete(papirusPaths.keys().next().value)
            papirusPaths.set(name, String(StandardPaths.locate(StandardPaths.GenericDataLocation,
                "icons/Papirus/48x48/apps/" + name + ".svg")))
        }
        return papirusPaths.get(name)
    }

    function plainBody(value) {
        return (value ?? "").replace(/<br\s*\/?\s*>/gi, "\n").replace(/<[^>]+>/g, "")
            .replace(/&(?:amp|lt|gt|quot|apos);/g, token =>
                ({"&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": '"', "&apos;": "'"})[token])
    }

    function announce(notice) {
        if (!notice || paused || showingInbox) return
        if (!notificationSound.running)
            notificationSound.exec(["paplay", "--volume=15500", "--client-name=Shinonome Notifications",
                "--stream-name=Notification", "--property=media.role=event",
                decodeURIComponent(StandardPaths.locate(StandardPaths.GenericDataLocation,
                    "sounds/freedesktop/stereo/message.oga").toString().replace(/^file:\/\//, ""))])
        const next = {
            id: notice.id, appName: notice.appName, summary: notice.summary, body: notice.body,
            desktopEntry: notice.desktopEntry, appIcon: notice.appIcon, image: notice.image,
            urgency: notice.urgency,
            duration: notice.expireTimeout === 0 ? 0 : notice.expireTimeout > 0 ? Math.max(1500, Math.min(15000, notice.expireTimeout * 1000))
                : notice.urgency === NotificationUrgency.Critical ? 8500 : 5200
        }
        const duplicate = banners.some(entry => entry.id === next.id)
        banners = duplicate ? banners.map(entry => entry.id === next.id ? next : entry)
            : [...banners, next].slice(-4)
    }
    Process { id: notificationSound }
    function clearBanners() {
        banners = []
    }
    function removeBanners(ids) {
        banners = banners.filter(entry => !ids.includes(entry.id))
    }
}
