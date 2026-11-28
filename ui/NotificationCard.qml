pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import Quickshell
import Quickshell.Services.Notifications
import "../services"

Rectangle {
    id: card
    required property var entry
    property bool banner: false
    property bool expanded: false
    property real timeRemaining: 0
    signal activated()
    signal dismissed()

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
            const path = StandardPaths.locate(StandardPaths.GenericDataLocation, "icons/Papirus/48x48/apps/" + icon + ".svg")
            if (String(path)) return String(path)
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
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) activated() }
    Keys.onEnterPressed: event => { if (!event.isAutoRepeat) activated() }
    Keys.onSpacePressed: event => { if (!event.isAutoRepeat) activated() }

    HitArea {
        anchors.fill: parent
        description: card.entry?.summary || "Notification"
        feedbackRadius: card.radius
        onClicked: card.activated()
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
        x: 67; y: 11; width: Math.max(0, close.x - x - 7)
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
            visible: !card.expanded && !!text
            text: card.body
            font.pixelSize: 13; color: Theme.muted
            wrapMode: card.banner ? Text.Wrap : Text.NoWrap
            maximumLineCount: card.banner ? 2 : 1
        }
    }

    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 15; bottomMargin: 10 }
        height: 2; radius: 1
        color: Theme.raised
        visible: card.banner
        Rectangle {
            width: parent.width * card.timeRemaining; height: parent.height; radius: parent.radius
            color: Theme.primary
        }
    }

    HitArea {
        id: close
        anchors.right: parent.right; anchors.rightMargin: 8
        y: 8; width: 32; height: 32
        description: card.banner ? "Close banner" : "Dismiss notification"
        circle: 30
        activeFocusOnTab: !card.banner
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) card.dismissed() }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) card.dismissed() }
        onClicked: card.dismissed()
        Icon { anchors.centerIn: parent; name: "close"; size: 17; tint: close.hovered || close.activeFocus ? Theme.ink : Theme.muted }
    }
}
