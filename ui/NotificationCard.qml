pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import Quickshell
import Quickshell.Services.Notifications
import "../services"

Rectangle {
    id: card
    required property var entry
    property bool banner: false
    property bool expanded: false
    property real timeRemaining: 0
    property var actions: entry?.actions ?? []
    onEntryChanged: expanded = false
    function toggleActions() { if (actions.length) expanded = !expanded }
    signal dismissed()
    property real reveal: 1
    property real swipeX: 0
    property real swipeVelocity: 0
    readonly property bool dragging: swipe.active
    opacity: reveal * Math.max(0, 1 - Math.abs(swipeX) / Math.max(1, width * 0.8))
    transform: Translate { x: card.swipeX }
    function finishSwipe() {
        const flicked = Math.abs(swipeX) > 24 && swipeVelocity * Math.sign(swipeX) > 650
        if (Math.abs(swipeX) >= width * 0.32 || flicked) {
            fly.to = Math.sign(swipeX) * (width + 24)
            fly.start()
        } else snap.start()
    }
    NumberAnimation {
        id: snap
        target: card; property: "swipeX"; to: 0
        duration: 185; easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: fly
        target: card; property: "swipeX"
        duration: 165; easing.type: Easing.InCubic
        onFinished: card.dismissed()
    }
    DragHandler {
        id: swipe
        target: null
        yAxis.enabled: false
        enabled: !fly.running
        onActiveTranslationChanged: if (active) {
            card.swipeX = activeTranslation.x
            card.swipeVelocity = centroid.velocity.x
        }
        onActiveChanged: {
            if (active) { snap.stop(); card.swipeVelocity = 0 }
            else card.finishSwipe()
        }
        onCanceled: {
            fly.stop()
            snap.restart()
        }
    }

    readonly property string body: Inbox.plainBody(entry?.body).replace(/\s+/g, " ").trim()
    readonly property bool urgent: entry?.urgency === NotificationUrgency.Critical
    readonly property color base: banner ? Theme.surface : Theme.mix(Theme.low, Theme.raised, 0.58)
    readonly property string interfaceIcon: {
        const app = String(entry?.appName || "").toLocaleLowerCase()
        if (app === "recorder") return "video"
        if (app === "screenshot") return "screenshot"
        if (app === "color picker") return "colorize"
        return ""
    }
    readonly property string artwork: {
        if (interfaceIcon) return ""
        const desktopId = (entry?.desktopEntry || "").replace(/\.desktop$/, "")
        const app = entry?.appName || ""
        const desktop = DesktopEntries.byId(desktopId) ?? DesktopEntries.heuristicLookup(app)
        const candidates = [desktop?.icon, entry?.appIcon, desktopId, app.toLowerCase(), entry?.image]
        for (const icon of candidates) {
            if (!icon || !/^[\w.-]+$/.test(icon)) continue
            const path = Inbox.papirusIcon(icon)
            if (path) return path
        }
        for (const icon of candidates) {
            if (!icon) continue
            if (icon.startsWith("/")) return Qt.resolvedUrl("file://" + icon)
            if (/^(image|file|qrc):/.test(icon)) return icon
            if (!icon.includes(":")) {
                const path = Quickshell.iconPath(icon, true)
                if (path) return path
            }
        }
        return ""
    }

    radius: banner ? 21 : 14
    implicitHeight: Math.max(badge.height, content.implicitHeight) + (banner ? 34 : 26)
    color: expanded ? Theme.mix(base, Theme.primary, 0.10) : base
    Behavior on color { ColorAnimation { duration: 145 } }
    activeFocusOnTab: !banner && enabled
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) toggleActions() }
    Keys.onEnterPressed: event => { if (!event.isAutoRepeat) toggleActions() }
    Keys.onDeletePressed: dismissed()
    Keys.onSpacePressed: event => { if (!event.isAutoRepeat) toggleActions() }

    HitArea {
        anchors.fill: parent
        description: card.entry?.summary || "Notification"
        feedbackRadius: card.radius
        onClicked: card.toggleActions()
    }

    Rectangle {
        id: badge
        x: 13; y: 13
        width: 42; height: 42; radius: 14
        color: Theme.mix(Theme.raised, Theme.primary, card.urgent ? 0.32 : 0.12)
        Icon {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: card.interfaceIcon ? -3 : 0
            name: card.interfaceIcon || "notification"; size: 22; tint: Theme.primary
            visible: !!card.interfaceIcon || artworkImage.status !== Image.Ready
        }
        Image {
            id: artworkImage
            anchors.centerIn: parent; width: 28; height: 28
            fillMode: Image.PreserveAspectFit
            source: card.artwork
            sourceSize: Qt.size(72, 72)
            asynchronous: true
            visible: !card.interfaceIcon
        }
    }

    Column {
        id: content
        x: 67; y: 11; width: Math.max(0, card.width - x - 15)
        spacing: 2
        Label {
            width: parent.width; height: 17
            text: card.entry?.appName || "Notification"
            font.pixelSize: 12; color: card.urgent ? Theme.primary : Theme.muted
        }
        Label {
            width: parent.width; height: 23
            text: card.entry?.summary || "Notification"
            font.pixelSize: 16; font.weight: Font.DemiBold
        }
        Label {
            width: parent.width; height: implicitHeight
            visible: !!text
            text: card.body
            font.pixelSize: 13; color: Theme.muted
            wrapMode: card.banner ? Text.Wrap : Text.NoWrap
            maximumLineCount: card.banner ? 2 : 1
        }
        Item {
            id: actionArea
            width: content.width
            height: card.expanded && card.actions.length ? actionLoader.implicitHeight + 7 : 0
            clip: true
            enabled: card.expanded
            Behavior on height { NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
            Loader {
                id: actionLoader
                y: 7; width: parent.width
                active: card.expanded || actionArea.height > 0
                sourceComponent: Flow {
                    id: buttons
                    spacing: 6
                    Repeater {
                        model: card.actions
                        Basic.Button {
                            id: action
                            required property var modelData
                            text: modelData.text || "Open"
                            width: Math.min(buttons.width, implicitWidth)
                            implicitHeight: 30
                            onClicked: modelData.invoke()
                            contentItem: Label { text: action.text; font.pixelSize: 12; color: Theme.ink }
                            background: Surface {
                                radius: 9
                                color: action.down ? Theme.selection : action.hovered || action.activeFocus ? Theme.hover : Theme.raised
                            }
                        }
                    }
                }
            }
        }
    }

    Loader {
        anchors.fill: parent
        active: card.banner && (card.entry?.duration ?? 0) > 0
        sourceComponent: TimeoutOutline {
            progress: card.timeRemaining
            cornerRadius: card.radius
        }
    }
}
