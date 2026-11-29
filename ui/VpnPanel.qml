pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Effects
import "../services"

FocusScope {
    id: panel
    required property bool opened
    implicitWidth: 500
    implicitHeight: header.height + body.wantedHeight + footer.height + 36
    property bool manage: false
    property bool adding: false
    property string removing: ""
    readonly property bool busy: Vpn.operation !== ""
    readonly property string query: search.text.trim().toLocaleLowerCase()
    readonly property var filtered: Vpn.servers.filter(server =>
        !query || (server.name + " " + server.country + " " + server.protocol).toLocaleLowerCase().includes(query))
    readonly property var activeServer: Vpn.servers.find(server => server.id === Vpn.active)
    readonly property string summary: Vpn.operation === "connect" ? (Vpn.active ? "Switching server…" : "Connecting…")
        : Vpn.operation === "disconnect" ? "Disconnecting…"
        : Vpn.interrupted ? "Tunnel interrupted"
        : Vpn.active ? (activeServer ? "Connected · " + activeServer.name : "Connected")
        : "Disconnected"

    onOpenedChanged: {
        Vpn.opened = opened
        if (!opened) {
            url.clear()
            adding = false
            removing = ""
        }
    }
    Component.onCompleted: if (opened) Vpn.opened = true
    Component.onDestruction: if (opened) Vpn.opened = false

    Keys.onEscapePressed: event => {
        event.accepted = adding || !!removing
        if (adding) { url.clear(); adding = false }
        else if (removing) removing = ""
    }

    Rectangle {
        anchors.fill: parent
        radius: 25
        color: Theme.surface
        Behavior on color { ColorAnimation { duration: 155 } }
    }

    Column {
        id: header
        x: 17; y: 17; width: parent.width - 34
        spacing: 10
        Surface {
            width: parent.width; height: 64; radius: 17
            color: Vpn.active ? Theme.mix(Theme.low, Theme.primary, 0.07) : Theme.low
            Behavior on color { ColorAnimation { duration: 150 } }
            Surface {
                x: 10; width: 44; height: 44; radius: 13
                anchors.verticalCenter: parent.verticalCenter
                color: Vpn.active ? Theme.selection : Theme.raised
                Behavior on color { ColorAnimation { duration: 150 } }
                Image {
                    anchors.centerIn: parent; width: 30; height: 30
                    sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
                    source: "../assets/vpn-shield.svg"
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: Vpn.active ? Theme.primary : Theme.muted
                    }
                }
            }
            Label {
                x: 65; y: 11; width: Math.max(0, parent.width - x - disconnect.width - 18)
                text: "VPN"; height: 24; font.pixelSize: 21; font.weight: Font.DemiBold
            }
            Label {
                x: 65; y: 36; width: Math.max(0, parent.width - x - disconnect.width - 18)
                text: panel.summary; color: Vpn.active ? Theme.primary : Theme.muted
            }
            Action {
                id: disconnect
                anchors.right: parent.right; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? implicitWidth : 0
                visible: !!Vpn.active
                enabled: !panel.busy
                icon: "power"; label: panel.width >= 390 ? "Disconnect" : ""; description: "Disconnect system VPN"
                background: Theme.raised
                onClicked: Vpn.request("disconnect")
            }
        }
        Item {
            width: parent.width; height: 38
            Surface {
                width: tabs.implicitWidth + 8; height: parent.height; radius: 13; color: Theme.low
                Row {
                    id: tabs
                    x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                    Action {
                        icon: ""; label: "Servers"; description: label
                        padding: 14
                        labelColor: panel.manage ? Theme.muted : Theme.primary
                        background: panel.manage ? "transparent" : Theme.selection
                        onClicked: { panel.manage = false; panel.adding = false; url.clear(); panel.removing = "" }
                    }
                    Action {
                        icon: ""; label: "Subscriptions"; description: label
                        padding: 14
                        labelColor: panel.manage ? Theme.primary : Theme.muted
                        background: panel.manage ? Theme.selection : "transparent"
                        onClicked: panel.manage = true
                    }
                }
            }
            Action {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: panel.adding ? "check" : ""
                iconSource: panel.adding ? "" : "../assets/vpn-add.svg"
                label: panel.adding ? "Import" : panel.width >= 440 ? "Add subscription" : ""
                description: panel.adding ? "Import subscription" : "Add subscription"
                labelColor: Theme.primary
                background: Theme.selection
                height: 36; padding: 12
                enabled: !panel.busy && (!panel.adding || !!url.text.trim())
                onClicked: {
                    if (panel.adding) panel.addSubscription()
                    else {
                        panel.manage = true
                        panel.adding = true
                        url.forceActiveFocus()
                    }
                }
            }
        }
        Field {
            id: search
            width: parent.width
            visible: !panel.manage && Vpn.servers.length > 0
            placeholderText: "Search servers"
            fieldIcon: "search"
            Accessible.name: placeholderText
        }
        Field {
            id: url
            width: parent.width
            visible: panel.manage && panel.adding
            placeholderText: "HTTPS subscription URL"
            Accessible.name: placeholderText
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            enabled: !panel.busy
            maximumLength: 8192
            onAccepted: panel.addSubscription()
        }
    }
    function addSubscription() {
        if (url.text.trim() && Vpn.request("add", {url: url.text.trim()})) {
            url.clear()
            adding = false
        }
    }

    Item {
        id: body
        x: 17; y: header.y + header.height + 8; width: parent.width - 34
        height: Math.max(0, Math.min(wantedHeight, panel.height - y - footer.height - 11))
        readonly property int entryCount: panel.manage ? Vpn.subscriptions.length : panel.filtered.length
        readonly property real wantedHeight: entryCount ? Math.min(385, entryCount * 53 - 5) : 47

        ListView {
            id: entries
            anchors.fill: parent
            clip: true
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            model: panel.manage ? Vpn.subscriptions : panel.filtered
            delegate: panel.manage ? subscriptionEntry : serverEntry
            Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
        }
        Label {
            width: parent.width; height: 42
            visible: !body.entryCount
            text: !Vpn.initialized && panel.busy ? "Loading subscriptions…"
                : !Vpn.subscriptions.length ? (panel.manage ? "No subscriptions yet." : "No servers yet.")
                : "No servers match your search."
            color: Theme.muted
        }
    }

    Label {
        id: footer
        x: 17; y: body.y + body.height + 4; width: parent.width - 34
        height: text ? 42 : 0
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        visible: !!text
        text: Vpn.error || (Vpn.operation === "add" || Vpn.operation === "refresh" ? "Downloading subscription…"
            : Vpn.initialized && !Vpn.available ? "Install sing-box and the system VPN integration."
            : Vpn.initialized && !Vpn.tun ? "The kernel TUN device is unavailable."
            : Vpn.competingTunnel ? "Disconnect the other active TUN (" + Vpn.competingTunnel + ") to connect." : "")
        color: Vpn.error ? Theme.recordingAccent : Theme.muted
    }

    Component {
        id: serverEntry
        Surface {
            id: server
            required property var modelData
            readonly property bool connected: Vpn.active === modelData.id && !Vpn.interrupted
            readonly property var latency: Vpn.latencies[modelData.id]
            width: entries.width - 8; height: 48; radius: 12
            color: connected ? Theme.selection : Theme.low
            Behavior on color { ColorAnimation { duration: 150 } }

            Action {
                id: connect
                anchors.right: parent.right; anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                icon: server.connected ? "check" : panel.width < 440 ? "play" : ""
                label: !server.connected && panel.width >= 440 ? "Connect" : ""
                labelColor: Theme.primary
                background: !server.connected && enabled ? Theme.raised : "transparent"
                opacity: server.connected || enabled ? 1 : 0.55
                description: server.connected ? "Connected" : "Connect to " + server.modelData.name
                enabled: !panel.busy && !server.connected && Vpn.available && Vpn.tun && !Vpn.competingTunnel
                onClicked: Vpn.request("connect", {id: server.modelData.id})
            }
            Action {
                id: ping
                anchors.right: connect.left; anchors.rightMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                icon: "scan"; description: "Test traffic through " + server.modelData.name
                label: Vpn.probing === server.modelData.id ? "…" : server.latency === undefined ? (panel.width >= 440 ? "Test" : "")
                    : server.latency < 0 ? "Unreachable" : server.latency + " ms"
                enabled: !Vpn.probing
                onClicked: Vpn.probe(server.modelData.id)
            }
            Label {
                x: 11; y: 4; height: 22; width: Math.max(0, ping.x - x - 7)
                text: server.modelData.name
                font.weight: server.connected ? Font.DemiBold : Font.Medium
            }
            Label {
                x: 11; y: 25; height: 17; width: Math.max(0, ping.x - x - 7)
                text: server.modelData.protocol + " · " + (server.modelData.country || "Country unknown")
                color: Theme.muted; font.pixelSize: 12
            }
        }
    }

    Component {
        id: subscriptionEntry
        Surface {
            id: subscription
            required property var modelData
            readonly property bool confirmed: panel.removing === modelData.id
            width: entries.width - 8; height: 48; radius: 12; color: Theme.low

            Action {
                id: remove
                anchors.right: parent.right; anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                icon: "delete"; label: subscription.confirmed ? "Remove" : ""
                description: "Remove " + subscription.modelData.name
                enabled: !panel.busy
                onClicked: {
                    if (subscription.confirmed) {
                        if (Vpn.request("remove", {id: subscription.modelData.id})) panel.removing = ""
                    } else panel.removing = subscription.modelData.id
                }
            }
            Action {
                id: refresh
                anchors.right: remove.left; anchors.rightMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                icon: subscription.confirmed ? "close" : "refresh"
                description: subscription.confirmed ? "Cancel removal" : "Refresh " + subscription.modelData.name
                enabled: !panel.busy
                onClicked: {
                    if (subscription.confirmed) panel.removing = ""
                    else Vpn.request("refresh", {id: subscription.modelData.id})
                }
            }
            Label {
                x: 11; y: 4; height: 22; width: Math.max(0, refresh.x - x - 7)
                text: subscription.confirmed ? "Remove this subscription?" : subscription.modelData.name
            }
            Label {
                x: 11; y: 25; height: 17; width: Math.max(0, refresh.x - x - 7)
                text: subscription.modelData.servers.length + " servers" + (subscription.modelData.skipped
                    ? " · " + subscription.modelData.skipped + " unsupported" : "")
                color: Theme.muted; font.pixelSize: 12
            }
        }
    }

    component Action: Control {
        activeFocusOnTab: enabled
        height: 32
        opacity: enabled ? 1 : 0.55
        tint: Theme.primary
        background: activeFocus ? Theme.hover : "transparent"
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) clicked() }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) clicked() }
    }

    component Field: Basic.TextField {
        id: field
        property string fieldIcon: ""
        height: 36
        leftPadding: fieldIcon ? 35 : 11
        rightPadding: 11
        font.family: Theme.family; font.pixelSize: 13
        color: Theme.ink; placeholderTextColor: Theme.muted
        selectionColor: Theme.primary; selectedTextColor: Theme.onPrimary
        background: Rectangle {
            radius: 11; color: Theme.low
            border.width: field.activeFocus ? 1 : 0
            border.color: Theme.primary
            Icon {
                x: 11; anchors.verticalCenter: parent.verticalCenter
                visible: !!field.fieldIcon
                name: field.fieldIcon; size: 16; tint: Theme.muted
            }
        }
    }
}
