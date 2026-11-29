//@ pragma ShellId shinonome-shell
//@ pragma DataDir $BASE/shinonome-shell
//@ pragma StateDir $BASE/shinonome-shell
//@ pragma CacheDir $BASE/shinonome-shell
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "ui"
import "services"

ShellRoot {
    id: root
    property var activeWindow: null
    property string panel: "control-center"
    property string entry: "control-center"
    property var queued: null
    property var bannerOutput: null
    property string osdKind: ""
    property var osdOutput: null
    readonly property int brightnessPercent: DeskControls.light && DeskControls.lightValue >= 0
        ? Math.round(100 * DeskControls.lightValue / DeskControls.light.max) : -1
    property int previousBrightness: -1

    function showOsd(kind) {
        if (!preferredWindow) return
        osdOutput = preferredWindow
        osdKind = kind
        osdTimeout.restart()
    }
    onBrightnessPercentChanged: {
        if (previousBrightness >= 0 && brightnessPercent >= 0) showOsd("brightness")
        previousBrightness = brightnessPercent
    }
    Connections {
        target: SystemState.audio
        function onVolumeChanged() { root.showOsd("volume") }
        function onMutedChanged() { root.showOsd("volume") }
    }
    Timer {
        id: osdTimeout
        interval: 1650
        onTriggered: root.osdOutput = null
    }
    readonly property var preferredWindow: bars.instances.find(bar => bar.screen?.name === Compositor.focusedOutput)
        ?? bars.instances[0] ?? null

    Component.onCompleted: ClipboardHistory.captureCurrent()

    function isDrawer(name) { return name === "clipboard" || name === "wallpapers" || name === "launcher" || name === "screenshot" }
    function panelFor(name) {
        if (isDrawer(name)) return name
        if (name === "notes" || name === "calendar" || name === "resources" || name === "audio" || name === "media" || name === "vpn") return name
        return name === "control-center" || name === "notifications" || radioFor(name) ? "control-center" : ""
    }
    function radioFor(name) { return name === "wifi" || name === "bluetooth" ? name : "" }
    function showPanel(request) {
        panel = request.panel
        entry = request.name
        if (activeWindow === request.window) {
            if (entry === "notifications") request.window.focusInbox()
            else if (radioFor(entry)) request.window.revealRadio(entry)
        }
        activeWindow = request.window
    }
    function openPanel(name, target) {
        const kind = panelFor(name)
        if (!kind || !target) return false
        const request = { name, panel: kind, window: target }
        if (queued || activeWindow && (activeWindow !== target || panel !== kind)) {
            queued = request
            activeWindow = null
            switchPanel.restart()
        } else showPanel(request)
        return true
    }
    function matches(name) {
        if (queued) return name === queued.name || (name === "control-center" && queued.panel === name)
        if (!activeWindow) return false
        if (radioFor(name)) return panel === "control-center" && activeWindow.radio === name
        if (name === "notifications") return panel === "control-center" && entry === name
        return panel === name
    }
    function dismiss() {
        queued = null
        activeWindow = null
        switchPanel.stop()
    }
    Binding {
        target: Inbox
        property: "showingInbox"
        value: root.activeWindow !== null && root.panel === "control-center"
    }
    Connections {
        target: Inbox
        function onBannersChanged() {
            if (!Inbox.banners.length) root.bannerOutput = null
            else if (!root.bannerOutput) root.bannerOutput = root.preferredWindow
        }
    }
    Connections {
        target: Screenshot
        function onActionCompleted() { root.dismiss() }
    }
    onPreferredWindowChanged: if (Inbox.banners.length && !bannerOutput) bannerOutput = preferredWindow
    function lockSession() {
        if (!sessionLock.engage()) return false
        dismiss()
        return true
    }
    LockScreen { id: sessionLock }
    Connections {
        target: SessionActions
        function onLockRequested() { root.lockSession() }
    }
    Timer {
        id: switchPanel
        interval: 145
        onTriggered: {
            const request = root.queued
            root.queued = null
            if (request?.window) root.showPanel(request)
        }
    }
    Connections {
        target: CalendarNotes
        function onOpenRequested() { root.openPanel("calendar", root.preferredWindow) }
    }
    IpcHandler {
        target: "menu"
        function open(name: string): bool { return root.openPanel(name, root.preferredWindow) }
        function close(name: string): bool {
            if (!root.matches(name)) return false
            root.dismiss()
            return true
        }
        function toggle(name: string): bool {
            if (root.matches(name)) {
                root.dismiss()
                return true
            }
            return open(name)
        }
    }
    IpcHandler {
        target: "media"
        function playPause(): void { Media.player?.togglePlaying() }
        function previous(): void { Media.player?.previous() }
        function next(): void { Media.player?.next() }
    }
    IpcHandler {
        target: "screenshot"
        function area(): bool {
            const target = root.preferredWindow
            if (!target) return false
            Screenshot.reset()
            root.openPanel("screenshot", target)
            return true
        }
    }
    IpcHandler {
        target: "color"
        function pick(): bool {
            const target = root.preferredWindow
            if (!target) return false
            root.dismiss()
            ColorPicker.begin(target.modelData?.name ?? "")
            return true
        }
    }
    IpcHandler {
        target: "session"
        function lock(): bool { return root.lockSession() }
    }
    Variants {
        id: bars
        model: Quickshell.screens
        PanelWindow {
            id: window
            required property ShellScreen modelData
            readonly property string radio: controls.radio
            function focusInbox() { controls.focusInbox() }
            function revealRadio(key) { controls.radio = key }
            screen: modelData
            anchors { top: true; left: true; right: true }
            implicitHeight: Theme.barHeight
            margins { top: 4; left: 6; right: 6 }
            // The layer-shell protocol includes the anchored top margin in the reserved area.
            exclusiveZone: implicitHeight
            color: "transparent"
            WlrLayershell.namespace: "shinonome-shell-bar"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Component.onDestruction: {
                if (root.activeWindow === window || root.queued?.window === window) root.dismiss()
                if (root.bannerOutput === window) root.bannerOutput = null
            }
            IdleInhibitor { window: window; enabled: DeskControls.caffeine }

            Bar {
                id: bar
                anchors.fill: parent
                outputName: window.modelData?.name ?? ""
                onMenuRequested: section => {
                    if (root.activeWindow === window && root.matches(section)) root.dismiss()
                    else root.openPanel(section, window)
                }
            }

            PanelWindow {
                screen: window.modelData
                visible: !!Wallpaper.path
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "shinonome-shell-wallpaper"
                WlrLayershell.layer: WlrLayer.Bottom
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region {}
                Item {
                    id: backdrop
                    anchors.fill: parent
                    readonly property url requested: Wallpaper.imageUrl
                    property int front: -1

                    function loadNext() {
                        if (!String(requested) || wallpaperFade.running) return
                        const current = front === 0 ? wallpaperA : front === 1 ? wallpaperB : null
                        if (current && String(current.source) === String(requested)) return
                        const next = front === 0 ? wallpaperB : wallpaperA
                        if (String(next.source) !== String(requested)) next.source = requested
                        else if (next.status === Image.Ready) reveal(next)
                    }

                    function reveal(image) {
                        if (wallpaperFade.running || String(image.source) !== String(requested) || image.opacity === 1) return
                        image.z = 1
                        const previous = front === 0 ? wallpaperA : front === 1 ? wallpaperB : null
                        if (previous) previous.z = 0
                        wallpaperFade.target = image
                        wallpaperFade.start()
                    }

                    onRequestedChanged: Qt.callLater(loadNext)
                    Component.onCompleted: Qt.callLater(loadNext)

                    component WallpaperFrame: Image {
                        id: frame
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        opacity: 0
                        onStatusChanged: if (status === Image.Ready) backdrop.reveal(frame)
                    }
                    WallpaperFrame { id: wallpaperA }
                    WallpaperFrame { id: wallpaperB }

                    NumberAnimation {
                        id: wallpaperFade
                        property: "opacity"
                        from: 0; to: 1
                        duration: 310
                        easing.type: Easing.InOutCubic
                        onFinished: {
                            backdrop.front = target === wallpaperA ? 0 : 1
                            const previous = backdrop.front === 0 ? wallpaperB : wallpaperA
                            previous.opacity = 0
                            previous.source = ""
                            backdrop.loadNext()
                        }
                    }
                }
            }

            PanelWindow {
                screen: window.modelData
                visible: overlay.active || ColorPicker.selecting
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "shinonome-shell-menu"
                WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.keyboardFocus: Screenshot.selecting || ColorPicker.selecting || overlay.open && overlay.showCard
                    ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                mask: Region {
                    width: Math.ceil(overlay.width)
                    height: Math.ceil(overlay.height)
                    Region {
                        intersection: Intersection.Subtract
                        x: Math.floor(window.margins.left + bar.clockBounds.x)
                        y: Math.floor(window.margins.top + bar.clockBounds.y)
                        width: overlay.showCard && !avatarDialog.open ? Math.ceil(bar.clockBounds.width) : 0
                        height: Math.ceil(bar.clockBounds.height)
                    }
                    Region {
                        intersection: Intersection.Subtract
                        x: Math.floor(window.margins.left + bar.audioControlsLeft)
                        y: window.margins.top
                        width: overlay.showCard && !avatarDialog.open && root.panel === "control-center"
                            ? Math.ceil(bar.width - bar.audioControlsLeft) : 0
                        height: Math.ceil(bar.height)
                    }
                }

                    ScreenshotSelector {
                        anchors.fill: parent
                        z: 2
                        visible: Screenshot.selecting && Screenshot.outputName === window.modelData?.name
                        enabled: visible
                        outputName: window.modelData?.name ?? ""
                        onVisibleChanged: if (visible) forceActiveFocus()
                        onCancelled: {
                            Screenshot.cancelSelection()
                            root.dismiss()
                        }
                        onSelected: geometry => Screenshot.capture("area", outputName, geometry)
                    }

                    ColorPickerOverlay {
                        anchors.fill: parent
                        z: 3
                        visible: ColorPicker.selecting && ColorPicker.outputName === window.modelData?.name
                        enabled: visible
                        originX: window.screen?.x ?? 0
                        originY: window.screen?.y ?? 0
                        onVisibleChanged: if (visible) forceActiveFocus()
                        onCancelled: ColorPicker.cancel()
                        onPicked: (x, y) => ColorPicker.pick(x, y)
                    }

                    MenuOverlay {
                    id: overlay
                    anchors.fill: parent
                    open: root.activeWindow !== null
                        showCard: root.activeWindow === window && !Screenshot.selecting && !Screenshot.capturing
                    readonly property bool docked: root.isDrawer(root.panel)
                    readonly property bool screenshotMode: root.panel === "screenshot"
                    readonly property bool notesMode: root.panel === "notes"
                    readonly property bool vpnMode: root.panel === "vpn"
                    anchorRight: docked || notesMode ? (width + cardWidth) / 2 : window.margins.left + (root.panel === "calendar"
                        ? bar.clockCenter + cardWidth / 2 : root.panel === "resources"
                            ? bar.resourcesCenter + cardWidth / 2 : root.panel === "audio"
                                ? bar.audioCenter + cardWidth / 2 : root.panel === "media"
                                    ? bar.mediaCenter + cardWidth / 2 : bar.width - bar.inset)
                    anchorBottom: notesMode ? (height - cardHeight) / 2 : docked
                        ? height - (screenshotMode ? screenshotPanel.implicitHeight : drawer.implicitHeight) - 14
                        : window.margins.top + bar.height + (root.panel === "calendar" ? 8 : 10)
                    cardWidth: notesMode ? Math.min(880, width - 28) : vpnMode ? vpnLoader.item?.implicitWidth ?? 500 : screenshotMode ? screenshotPanel.implicitWidth : docked ? drawer.implicitWidth : root.panel === "calendar" ? calendar.implicitWidth : root.panel === "resources" ? resources.implicitWidth
                        : root.panel === "audio" ? audioPanel.implicitWidth : root.panel === "media" ? mediaPanel.implicitWidth : controls.implicitWidth
                    cardHeight: notesMode ? Math.min(594, Math.max(0, height - 28)) : screenshotMode ? Math.min(screenshotPanel.implicitHeight, Math.max(0, height - 26))
                        : docked ? Math.min(drawer.implicitHeight, Math.max(0, height - 26)) : root.panel === "calendar"
                        ? Math.min(calendar.implicitHeight, Math.max(0, height - anchorBottom - 8))
                        : Math.min(root.panel === "resources" ? resources.implicitHeight
                            : root.panel === "audio" ? audioPanel.implicitHeight
                            : root.panel === "media" ? mediaPanel.implicitHeight
                            : vpnMode ? vpnLoader.menuHeight : height,
                            Math.max(0, height - anchorBottom - 15))
                    cardOrigin: notesMode ? Item.Center : docked ? Item.Bottom : root.panel === "calendar" ? Item.Top : Item.TopRight
                    onDismissRequested: root.dismiss()

                    QuickDrawer {
                        id: drawer
                        anchors.fill: parent
                        visible: overlay.docked && root.panel !== "screenshot"
                        enabled: visible
                        opened: overlay.open && overlay.showCard && visible
                        mode: root.panel
                        focus: visible
                        onDismissRequested: root.dismiss()
                    }
                    ScreenshotPanel {
                        id: screenshotPanel
                        anchors.fill: parent
                        visible: root.panel === "screenshot"
                        enabled: visible
                        outputName: window.modelData?.name ?? ""
                        opened: visible && overlay.open && overlay.showCard
                        previewHeightLimit: Math.max(1, Math.min(420, overlay.height - 170))
                        onDismissRequested: {
                            Screenshot.reset()
                            root.dismiss()
                        }
                    }
                    ControlCenter {
                        id: controls
                        anchors.fill: parent
                        visible: root.panel === "control-center"
                        enabled: visible
                        opened: visible && overlay.open && overlay.showCard
                        focusInboxOnOpen: root.entry === "notifications"
                        requestedRadio: root.radioFor(root.entry)
                        onDismissRequested: overlay.dismissRequested()
                    }
                    AudioPanel {
                        id: audioPanel
                        anchors.fill: parent
                        visible: root.panel === "audio"
                        enabled: visible
                        opened: overlay.open && overlay.showCard && visible
                    }
                    MediaPanel {
                        id: mediaPanel
                        anchors.fill: parent
                        visible: root.panel === "media"
                        enabled: visible
                        opened: overlay.open && overlay.showCard && visible
                    }
                    ResourcesPanel {
                        id: resources
                        enabled: visible
                        anchors.fill: parent
                        visible: root.panel === "resources"
                    }
                    Loader {
                        id: vpnLoader
                        anchors.fill: parent
                        visible: overlay.vpnMode
                        active: visible && (overlay.showCard || overlay.reveal > 0) && overlay.active
                        asynchronous: true
                        sourceComponent: VpnPanel { opened: overlay.open && overlay.showCard }
                        property real menuHeight: item?.implicitHeight ?? 200
                        Behavior on menuHeight {
                            NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                        }
                    }
                    Loader {
                        id: notesLoader
                        anchors.fill: parent
                        visible: overlay.notesMode
                        active: visible && (overlay.showCard || overlay.reveal > 0) && overlay.active
                        asynchronous: true
                        source: "ui/NotesPanel.qml"
                        Binding {
                            target: notesLoader.item
                            property: "opened"
                            value: overlay.open && overlay.showCard
                            when: !!notesLoader.item
                        }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: 24
                        visible: notesLoader.visible && notesLoader.status === Loader.Loading
                        color: Theme.surface
                    }
                    CalendarPanel {
                        id: calendar
                        anchors.fill: parent
                        visible: root.panel === "calendar"
                        enabled: visible
                        opened: visible && overlay.open && overlay.showCard
                        today: bar.today
                    }
                }
                Item {
                    id: avatarDialog
                    anchors.fill: parent
                    z: 5
                    readonly property bool open: controls.opened && controls.avatarPickerOpen
                    property real reveal: open ? 1 : 0
                    visible: open || reveal > 0
                    enabled: open
                    Behavior on reveal {
                        NumberAnimation { duration: avatarDialog.open ? 190 : 145; easing.type: Easing.OutCubic }
                    }
                    onOpenChanged: {
                        if (!open) Qt.callLater(overlay.focusCard)
                        else if (picker.item) Qt.callLater(picker.item.focusFiles)
                    }
                    Rectangle { anchors.fill: parent; color: "#80000000"; opacity: avatarDialog.reveal }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: controls.avatarPickerOpen = false
                        onWheel: event => event.accepted = true
                    }
                    Loader {
                        id: picker
                        anchors.centerIn: parent
                        width: Math.min(640, parent.width - 28)
                        height: Math.min(475, parent.height - 28)
                        opacity: avatarDialog.reveal
                        scale: 0.965 + 0.035 * avatarDialog.reveal
                        active: avatarDialog.open || avatarDialog.reveal > 0
                        onLoaded: Qt.callLater(item.focusFiles)
                        sourceComponent: AvatarPicker {
                            hasAvatar: !!DeskControls.identity.avatar
                            onCancelled: controls.avatarPickerOpen = false
                            onAccepted: path => {
                                DeskControls.setAvatar(path)
                                controls.avatarPickerOpen = false
                            }
                        }
                    }
                }
            }

            PanelWindow {
                screen: window.modelData
                visible: osd.active
                anchors { top: true }
                margins.top: window.margins.top + Theme.barHeight + 10
                implicitWidth: 236; implicitHeight: 59
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "shinonome-shell-osd"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region {}
                LevelOsd {
                    id: osd
                    width: parent.width
                    opened: root.osdOutput === window
                    brightness: root.osdKind === "brightness"
                    percent: brightness ? root.brightnessPercent
                        : Math.round(100 * (SystemState.audio?.volume ?? 0))
                    muted: !brightness && !!SystemState.audio?.muted
                }
            }
            PanelWindow {
                screen: window.modelData
                visible: toast.active
                anchors { top: true; right: true }
                margins { top: window.margins.top + Theme.barHeight + 10; right: window.margins.right + bar.inset }
                implicitWidth: 382
                implicitHeight: toast.implicitHeight
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "shinonome-shell-notification"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region { item: toast }
                NotificationBanner {
                    id: toast
                    width: parent.width; height: implicitHeight
                    entries: root.bannerOutput === window ? Inbox.banners : []
                    onDismissed: entryId => Inbox.removeBanners([entryId])
                }
            }
        }
    }
}
