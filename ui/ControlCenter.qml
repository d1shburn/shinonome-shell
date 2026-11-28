pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Widgets
import "../services"

FocusScope {
    id: root
    required property bool opened
    signal dismissRequested()
    property bool focusInboxOnOpen: false
    property string requestedRadio: ""
    implicitWidth: 512
    focus: true

    readonly property var profile: DeskControls.identity
    readonly property int gutter: 18
    readonly property var sessionActions: [
        { key: "lock", title: "Lock", icon: "lock" },
        { key: "suspend", title: "Suspend", icon: "suspend" },
        { key: "logout", title: "Log out", icon: "logout", confirmation: "Log out of this session?" },
        { key: "reboot", title: "Reboot", icon: "reboot", confirmation: "Restart the computer?" },
        { key: "poweroff", title: "Power off", icon: "power", confirmation: "Shut down the computer?" }
    ]
    property var pendingAction: null
    property string radio: ""
    property var expandedRadio: null
    property var revealItem: null
    property bool avatarPickerOpen: false

    onOpenedChanged: {
        DeskControls.opened = opened
        if (opened) {
            if (!SessionActions.busy) SessionActions.error = ""
            radio = requestedRadio
            if (focusInboxOnOpen) Qt.callLater(focusInbox)
        } else {
            pendingAction = null
            radio = ""
            expandedRadio = null
            revealItem = null
            avatarPickerOpen = false
        }
        updateScan()
    }
    onRequestedRadioChanged: if (opened && requestedRadio) radio = requestedRadio
    Component.onDestruction: if (opened) {
        DeskControls.opened = false
        DeskControls.wifiPageVisible = false
        DeskControls.bluetoothPageVisible = false
    }
    onRadioChanged: {
        expandedRadio = radio === "wifi" && DeskControls.wifiNeedsSecret ? DeskControls.wifiTarget
            : radio === "bluetooth" && DeskControls.bluetoothOperation ? DeskControls.bluetoothTarget : null
        revealItem = null
        updateScan()
    }
    function focusInbox() {
        if (opened) (inboxViewport.visible ? inboxViewport : notifications).forceActiveFocus()
    }
    function updateScan() {
        DeskControls.wifiPageVisible = opened && radio === "wifi"
        DeskControls.bluetoothPageVisible = opened && radio === "bluetooth"
    }
    function toggleRadio(key) { radio = radio === key ? "" : key }
    function activateSession(action) {
        if (SessionActions.busy || pendingAction) return
        if (action.confirmation) pendingAction = action
        else SessionActions.run(action.key)
    }
    function confirmSession() {
        if (!pendingAction || SessionActions.busy) return
        const key = pendingAction.key
        pendingAction = null
        SessionActions.run(key)
    }
    function pct(value) { return Math.round(value * 100) + "%" }
    function bluetoothIcon(device) {
        switch (device?.icon) {
        case "audio-headset": return "headset"
        case "audio-headphones": return "headphones"
        case "input-keyboard": return "keyboard"
        case "audio-card":
        case "audio-speakers": return "speaker"
        case "video-display": return "tv"
        default: return "bluetooth"
        }
    }
    function wifiSecurity(value) {
        switch (value) {
        case WifiSecurityType.Open: return "Open network"
        case WifiSecurityType.WpaPsk: return "WPA Personal"
        case WifiSecurityType.Wpa2Psk: return "WPA2 Personal"
        case WifiSecurityType.Sae: return "WPA3 Personal"
        case WifiSecurityType.Owe: return "Enhanced Open"
        case WifiSecurityType.WpaEap:
        case WifiSecurityType.Wpa2Eap:
        case WifiSecurityType.Wpa3SuiteB192: return "Enterprise security"
        case WifiSecurityType.StaticWep:
        case WifiSecurityType.DynamicWep: return "WEP"
        default: return "Security unknown"
        }
    }
    function keepVisible(item) {
        revealItem = item
        ensureVisible.restart()
    }
    function syncDevices(model, devices) {
        for (let i = model.count - 1; i >= 0; i--) {
            if (!devices.includes(model.get(i).entry)) model.remove(i)
        }
        for (let i = 0; i < devices.length; i++) {
            let found = i
            while (found < model.count && model.get(found).entry !== devices[i]) found++
            if (found === model.count) model.insert(i, {entry: devices[i]})
            else if (found !== i) model.move(found, i, 1)
        }
    }
    function syncWifi() { syncDevices(wifiItems, DeskControls.networks) }
    function syncBluetooth() { syncDevices(blueItems, DeskControls.bluetoothDevices) }
    ListModel { id: wifiItems }
    ListModel { id: blueItems }
    Component.onCompleted: { syncWifi(); syncBluetooth() }
    Connections {
        target: DeskControls
        function onNetworksChanged() { root.syncWifi() }
        function onBluetoothDevicesChanged() { root.syncBluetooth() }
    }
    Connections {
        target: SessionActions
        function onSucceeded() { if (root.opened) root.dismissRequested() }
        function onErrorChanged() {
            if (root.opened && SessionActions.error) DeskControls.report(SessionActions.error)
        }
    }
    Keys.onEscapePressed: event => {
        event.accepted = !!pendingAction
        if (event.accepted) pendingAction = null
    }
    Timer {
        id: ensureVisible
        interval: 205
        onTriggered: {
            const item = root.revealItem
            const viewport = root.radio === "wifi" ? wifiList.viewport : bluetoothList.viewport
            if (!item || !item.visible || !viewport.visible) return
            const top = item.mapToItem(viewport.contentItem, 0, 0).y
            const bottom = top + item.height + 10
            const maxScroll = Math.max(0, viewport.contentHeight - viewport.height)
            if (top < viewport.contentY) viewport.contentY = Math.min(top, maxScroll)
            else if (bottom > viewport.contentY + viewport.height)
                viewport.contentY = Math.min(maxScroll, top, bottom - viewport.height)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 26
        color: Theme.surface
        Behavior on color { ColorAnimation { duration: 155 } }
    }
    Item {
        id: masthead
        x: root.gutter; y: 18
        width: parent.width - 2 * x; height: 101

        Rectangle {
            id: portrait
            width: 50; height: width; radius: 17
            color: Theme.raised
            ClippingRectangle {
                anchors.fill: parent; radius: portrait.radius
                color: Theme.raised
                Icon {
                    anchors.centerIn: parent; name: "person"; size: 26; tint: Theme.primary
                    opacity: 1 - avatar.opacity
                }
                Image {
                    id: avatar
                    anchors.fill: parent
                    source: root.profile.avatar || ""; sourceSize: Qt.size(144, 144)
                    fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false
                    retainWhileLoading: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 175; easing.type: Easing.OutCubic } }
                }
            }
            Rectangle {
                anchors.fill: parent; radius: parent.radius
                color: Theme.mix(Theme.surface, Theme.primary, 0.16)
                opacity: portraitHit.pressed ? 0.82 : portraitHit.hovered || root.avatarPickerOpen ? 0.67 : 0
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Icon { anchors.centerIn: parent; name: "edit"; size: 20; tint: Theme.ink }
            }
            HitArea {
                id: portraitHit; anchors.fill: parent; feedbackRadius: portrait.radius
                description: "Change avatar"; visualFeedback: false
                onClicked: root.avatarPickerOpen = true
            }
        }
        Label {
            x: 62; y: 1; width: parent.width - x; height: 28
            text: root.profile.name || root.profile.user || "Session"
            font.pixelSize: 22; font.weight: Font.DemiBold
        }
        Label {
            x: 62; y: 28; width: parent.width - x; height: 21
            text: root.profile.distro || "Linux"
            font.pixelSize: 13; color: Theme.muted
        }
        Row {
            id: sessionTools
            y: 63; width: parent.width; spacing: 6
            opacity: root.pendingAction ? 0 : 1
            visible: opacity > 0
            enabled: !root.pendingAction
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Repeater {
                model: root.sessionActions
                Button {
                    required property var modelData
                    title: modelData.title; symbol: modelData.icon
                    textVisible: false; width: Math.floor((sessionTools.width - 4 * sessionTools.spacing) / 5)
                    height: 37; iconSize: 20
                    enabled: !SessionActions.busy
                    onTriggered: root.activateSession(modelData)
                }
            }
        }
        Item {
            y: 59; width: parent.width; height: 44
            opacity: root.pendingAction ? 1 : 0
            visible: opacity > 0
            enabled: !!root.pendingAction
            Behavior on opacity { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }
            Label {
                width: parent.width - confirmation.width - 6; height: parent.height
                text: root.pendingAction?.confirmation || ""
                wrapMode: Text.WordWrap; maximumLineCount: 2
                font.pixelSize: 12; color: Theme.primary
            }
            Row {
                id: confirmation
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Button { height: 34; title: "Cancel"; onTriggered: root.pendingAction = null }
                Button { height: 34; title: root.pendingAction?.title || "Confirm"; emphasis: true; onTriggered: root.confirmSession() }
            }
        }
    }

    Column {
        id: controls
        x: root.gutter; y: masthead.y + masthead.height + 7
        width: parent.width - 2 * x
        spacing: 11

        Surface {
            width: parent.width; height: levels.implicitHeight + 8
            color: Theme.low; radius: 15
            Column {
                id: levels
                x: 8; y: 4; width: parent.width - 16
                Meter {
                    symbol: "brightness"; title: "Brightness"; canMute: false
                    available: !!DeskControls.light && DeskControls.lightValue >= 0
                    visible: available
                    level: DeskControls.light ? Math.max(0, DeskControls.lightValue) / DeskControls.light.max : 0
                    onMoved: value => DeskControls.setBrightness(value)
                }
                OutputMeter {}
            }
        }
        Row {
            id: radioButtons
            width: parent.width; spacing: 8
            RadioHeader {
                id: wifiHeader
                width: Math.floor((radioButtons.width - radioButtons.spacing) / 2)
                title: "Wi-Fi"; symbol: "wifi"; on: DeskControls.wifiOn
                detail: on ? DeskControls.connectedNetwork?.name || "" : ""
                expanded: root.radio === "wifi"
                onDisclosureRequested: root.toggleRadio("wifi")
            }
            RadioHeader {
                id: bluetoothHeader
                width: radioButtons.width - wifiHeader.width - radioButtons.spacing
                title: "Bluetooth"; symbol: "bluetooth"; on: !!DeskControls.adapter?.enabled
                detail: on ? DeskControls.bluetoothDevices.find(device => device.connected)?.name || "" : ""
                expanded: root.radio === "bluetooth"
                onDisclosureRequested: root.toggleRadio("bluetooth")
            }
        }
        Item {
            width: parent.width; height: wifiList.height + bluetoothList.height
            visible: root.radio !== "" || height > 0
            readonly property real room: Math.max(0, Math.min(256,
                root.height - controls.y - radioButtons.y - radioButtons.height - 152))
            RadioList {
                id: wifiList
                heightLimit: parent.room; expanded: wifiHeader.expanded
                toolbar: wifiTools; contents: wifi
            }
            RadioList {
                id: bluetoothList
                y: wifiList.height; heightLimit: parent.room; expanded: bluetoothHeader.expanded
                toolbar: bluetoothTools; contents: bluetooth
            }
        }
    }

    Rectangle {
        id: notifications
        x: root.gutter; y: controls.y + controls.height + 13
        width: parent.width - 2 * x; height: Math.max(0, parent.height - y - root.gutter)
        color: Theme.low; radius: 15
        Column {
            anchors.centerIn: parent; width: parent.width; spacing: 10
            visible: !Inbox.entries.length
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "notification"; size: 29; tint: Theme.muted
            }
            Label {
                width: parent.width; height: 25
                horizontalAlignment: Text.AlignHCenter
                text: "No notifications"; font.pixelSize: 16; color: Theme.muted
            }
        }
        Flickable {
            id: inboxViewport
            anchors { top: notificationTools.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
            anchors.margins: 8
            anchors.topMargin: 2
            contentWidth: width
            contentHeight: inboxFeed.height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            clip: true
            activeFocusOnTab: true
            visible: !!Inbox.entries.length
            Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
            NotificationFeed { id: inboxFeed; width: inboxViewport.width - 5 }
        }
        Row {
            id: notificationTools
            x: 11; y: 6; width: parent.width - 2 * x; spacing: 3
            visible: !!Inbox.entries.length
            Label {
                width: Math.max(0, parent.width - actions.width - parent.spacing); height: actions.height
                text: "Notifications"; font.pixelSize: 17; font.weight: Font.DemiBold
            }
            Row {
                id: actions
                spacing: 3
                Button {
                    title: "Do Not Disturb"
                    height: 33
                    color: Inbox.paused ? Theme.primary : Theme.raised
                    labelColor: Inbox.paused ? Theme.onPrimary : Theme.muted
                    Accessible.checkable: true
                    Accessible.checked: Inbox.paused
                    enabled: Inbox.receiving
                    onTriggered: Inbox.togglePause()
                }
                Button {
                    title: "Clear"
                    height: 33
                    labelColor: Theme.muted
                    enabled: Inbox.entries.length > 0
                    onTriggered: Inbox.clear()
                }
            }
        }
    }

    Rectangle {
        anchors.right: parent.right; anchors.rightMargin: root.gutter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 18
        width: Math.min(parent.width - 2 * root.gutter, feedback.implicitWidth + 32)
        height: 42; radius: 12
        color: Theme.raised
        opacity: DeskControls.feedback ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 145 } }
        Label {
            id: feedback
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
            text: DeskControls.feedback
            Accessible.role: Accessible.AlertMessage
        }
    }

    component Button: Rectangle {
        id: button
        required property string title
        property string symbol: ""
        property bool textVisible: true
        property bool plain: false
        property bool emphasis: false
        property int iconSize: 20
        property color accent: Theme.primary
        property color labelColor: emphasis ? accent : Theme.ink
        signal triggered()
        radius: 12
        implicitHeight: 40
        implicitWidth: !textVisible ? 44 : titleText.implicitWidth + (symbol ? 50 : 28)
        color: plain ? "transparent" : emphasis ? Theme.mix(Theme.raised, accent, 0.24) : Theme.raised
        opacity: enabled ? 1 : 0.45
        scale: hit.pressed ? 0.977 : 1
        Behavior on color { ColorAnimation { duration: 125 } }
        Behavior on scale { NumberAnimation { duration: 105; easing.type: Easing.OutCubic } }
        activeFocusOnTab: visible && enabled
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) triggered() }
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) triggered() }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) triggered() }
        Rectangle {
            anchors.fill: parent; radius: button.radius
            color: button.accent; opacity: button.activeFocus ? 0.14 : 0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }
        Icon {
            id: buttonIcon
            anchors.verticalCenter: parent.verticalCenter
            x: button.textVisible ? 12 : (parent.width - width) / 2
            name: button.symbol
            visible: !!name; size: button.iconSize
            tint: button.emphasis || button.plain || !button.textVisible ? button.accent : Theme.ink
        }
        Label {
            id: titleText
            x: button.symbol ? 40 : 14
            width: Math.max(0, parent.width - x - 9); height: parent.height
            text: button.title; visible: button.textVisible
            font.pixelSize: 14; font.weight: button.emphasis ? Font.DemiBold : Font.Medium
            color: button.labelColor
        }
        HitArea {
            id: hit
            anchors.fill: parent
            description: button.title
            feedbackRadius: button.radius
            onClicked: button.triggered()
        }
    }

    component Heading: Label {
        width: parent.width; height: 30
        font.pixelSize: 16; font.weight: Font.DemiBold
        color: Theme.muted
    }
    component Note: Label {
        width: parent.width; height: implicitHeight + 12
        maximumLineCount: 3
        wrapMode: Text.WordWrap
        font.pixelSize: 13; color: Theme.muted
    }
    component Divider: Rectangle {
        width: parent.width; height: 1
        color: Theme.raised
    }
    component Page: Column { spacing: 7 }
    component DeviceLine: Rectangle {
        id: line
        required property string title
        required property string detail
        required property string symbol
        property string value: ""
        property bool connected: false
        property bool expanded: false
        signal activated()
        height: 44; radius: 11
        color: expanded ? Theme.selection : hit.hovered || activeFocus ? Theme.hover
            : connected ? Theme.mix(Theme.low, Theme.primary, 0.075) : "transparent"
        Behavior on color { ColorAnimation { duration: 140 } }
        activeFocusOnTab: enabled
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) activated() }
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) activated() }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) activated() }

        Icon {
            x: 13; anchors.verticalCenter: parent.verticalCenter
            name: line.symbol; size: 20
            tint: line.connected ? Theme.primary : Theme.muted
        }
        Label {
            x: 43; y: line.detail ? 2 : (parent.height - height) / 2; height: 22
            width: Math.max(0, line.width - x - ending.width - 22)
            text: line.title
            font.pixelSize: 14; font.weight: line.connected || line.expanded ? Font.DemiBold : Font.Medium
        }
        Label {
            x: 43; y: 23; height: 17
            width: Math.max(0, line.width - x - ending.width - 22)
            text: line.detail; color: Theme.muted
            visible: !!text
        }
        Row {
            id: ending
            anchors.right: parent.right; anchors.rightMargin: 13
            anchors.verticalCenter: parent.verticalCenter; spacing: 10
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: "check"; size: 15; tint: Theme.primary
                visible: line.connected
            }
            Label { anchors.verticalCenter: parent.verticalCenter; text: line.value; color: Theme.muted; visible: !!text }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: "back"; size: 16
                smoothTransform: true
                rotation: line.expanded ? 90 : -90
                tint: line.expanded ? Theme.primary : Theme.muted
                Behavior on rotation { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
            }
        }
        HitArea {
            id: hit
            anchors.fill: parent
            description: line.title + (line.expanded ? ", collapse" : ", expand")
            visualFeedback: false
            onClicked: line.activated()
        }
    }

    component Accordion: Item {
        id: accordion
        required property var device
        required property string title
        required property string detail
        required property string symbol
        property string value: ""
        property bool connected: false
        required property bool separator
        property bool pendingConfirmation: false
        property alias actions: fold.sourceComponent
        readonly property bool expanded: root.expandedRadio === device && !!device
        width: parent.width; height: summary.height + drawer.height + 10 + (separator ? 1 : 0)
        onExpandedChanged: {
            if (expanded) root.keepVisible(accordion)
            else pendingConfirmation = false
        }
        onYChanged: if (expanded) root.keepVisible(accordion)
        DeviceLine {
            id: summary
            x: 5; y: 5; width: parent.width - 10
            title: accordion.title; detail: accordion.detail; symbol: accordion.symbol
            value: accordion.value; connected: accordion.connected; expanded: accordion.expanded
            onActivated: root.expandedRadio = accordion.expanded ? null : accordion.device
        }
        Item {
            id: drawer
            y: summary.y + summary.height
            width: parent.width; height: accordion.expanded ? fold.implicitHeight + 19 : 0
            clip: true
            Behavior on height { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            Loader {
                id: fold
                x: 13; y: 10 + 5 * (1 - opacity); width: parent.width - 26
                active: accordion.expanded || drawer.height > 0
                enabled: accordion.expanded
                opacity: accordion.expanded ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 145; easing.type: Easing.OutCubic } }
                onImplicitHeightChanged: if (accordion.expanded) root.keepVisible(accordion)
            }
        }
        Divider {
            x: 9; width: parent.width - 18
            anchors.bottom: parent.bottom
            visible: accordion.separator
        }
    }

    component RadioHeader: Rectangle {
        id: radioHeader
        required property string title
        required property string detail
        required property string symbol
        required property bool on
        required property bool expanded
        signal disclosureRequested()

        height: 54; radius: 15
        color: expanded ? Theme.selection : Theme.low
        Behavior on color { ColorAnimation { duration: 140 } }
        activeFocusOnTab: true
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) disclosureRequested() }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) disclosureRequested() }
        HitArea {
            anchors.fill: parent
            description: (radioHeader.expanded ? "Collapse " : "Show ") + radioHeader.title
            feedbackRadius: radioHeader.radius
            onClicked: radioHeader.disclosureRequested()
        }
        Surface {
            x: 9; width: 34; height: 34; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            color: radioHeader.on ? Theme.selection : Theme.raised
            Icon {
                anchors.centerIn: parent
                name: radioHeader.symbol; size: 20
                tint: radioHeader.on || radioHeader.activeFocus ? Theme.primary : Theme.muted
            }
        }
        Label {
            x: 52; y: radioHeader.detail ? 7 : (parent.height - height) / 2
            height: 22; width: Math.max(0, indicator.x - x - 4)
            text: radioHeader.title; font.pixelSize: 15; font.weight: Font.DemiBold
        }
        Label {
            x: 52; y: 28; height: 18; width: Math.max(0, indicator.x - x - 4)
            text: radioHeader.detail; font.pixelSize: 11; color: Theme.muted
            visible: !!text
        }
        Icon {
            id: indicator
            anchors.right: parent.right; anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            size: 16; name: "back"; tint: Theme.muted
            smoothTransform: true
            rotation: radioHeader.expanded ? 90 : -90
            Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
    }

    component RadioList: Item {
        id: list
        required property bool expanded
        required property real heightLimit
        required property Component toolbar
        required property Component contents
        property alias viewport: scroller
        width: parent.width
        height: expanded ? Math.min(heightLimit, controlsBar.height + scroller.contentHeight + 3) : 0
        visible: expanded || height > 0
        enabled: expanded
        clip: true
        Behavior on height { NumberAnimation { duration: 205; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            color: Theme.low; radius: 16
        }
        Loader {
            id: controlsBar
            x: 8; y: 3; width: list.width - 16
            active: list.expanded || list.height > 0
            sourceComponent: list.toolbar
        }
        Flickable {
            id: scroller
            y: controlsBar.y + controlsBar.height
            width: parent.width; height: Math.max(0, parent.height - y)
            contentWidth: width
            contentHeight: panel.height + 5
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            clip: true
            Basic.ScrollBar.vertical: Basic.ScrollBar { policy: Basic.ScrollBar.AsNeeded }
            Loader {
                id: panel
                width: scroller.width - 16
                active: list.expanded || list.height > 0
                sourceComponent: list.contents
                x: 7
            }
        }
    }

    component Switch: Item {
        id: toggle
        required property string name
        required property bool checked
        signal toggled()
        width: 50; height: 40
        activeFocusOnTab: enabled
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) toggled() }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) toggled() }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width; height: 26; radius: 13
            color: toggle.checked ? Theme.primary : Theme.mix(Theme.raised, Theme.muted, toggle.activeFocus ? 0.35 : 0.18)
            opacity: toggle.enabled ? 1 : 0.42
            Behavior on color { ColorAnimation { duration: 150 } }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: toggle.checked ? parent.width - width - 4 : 4
                width: 18; height: 18; radius: 9
                color: toggle.checked ? Theme.onPrimary : Theme.muted
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on x { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
                Icon {
                    anchors.centerIn: parent
                    name: "check"; size: 13; tint: Theme.primary
                    opacity: toggle.checked ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 130 } }
                }
            }
        }
        HitArea {
            anchors.fill: parent
            visualFeedback: false
            description: toggle.name + (toggle.checked ? ", on" : ", off")
            onClicked: toggle.toggled()
        }
    }

    component Secret: Column {
        id: secret
        required property string prompt
        property string submitText: "Connect"
        property bool fieldVisible: true
        property bool password: true
        property bool numeric: false
        property int minLength: 1
        property int maxLength: 64
        property bool canAccept: true
        readonly property bool valid: canAccept && (!fieldVisible || field.acceptableInput && field.length >= minLength
            && (password && field.length === 64 ? /^[0-9a-fA-F]+$/.test(field.text) : true))
        signal accepted(string value)
        signal cancelled()
        spacing: 8
        Note { text: secret.prompt }
        Rectangle {
            width: parent.width; height: 43; radius: 11
            color: field.activeFocus ? Theme.hover : Theme.low
            Behavior on color { ColorAnimation { duration: 125 } }
            visible: secret.fieldVisible
            TextInput {
                id: field
                anchors.fill: parent; anchors.leftMargin: 13; anchors.rightMargin: 13
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                color: Theme.ink; selectionColor: Theme.primary; selectedTextColor: Theme.onPrimary
                font.family: Theme.family; font.pixelSize: 15
                font.hintingPreference: Font.PreferVerticalHinting
                renderType: TextInput.NativeRendering
                Accessible.name: secret.prompt
                echoMode: secret.password ? TextInput.Password : TextInput.Normal
                inputMethodHints: secret.numeric ? Qt.ImhDigitsOnly : secret.password
                    ? Qt.ImhHiddenText | Qt.ImhNoPredictiveText : Qt.ImhNoPredictiveText
                validator: secret.numeric ? digits : null
                maximumLength: secret.maxLength
                RegularExpressionValidator { id: digits; regularExpression: /^[0-9]{1,6}$/ }
                onAccepted: if (secret.valid) secret.accepted(text)
            }
        }
        Flow {
            width: parent.width; spacing: 8
            Button {
                visible: secret.canAccept; enabled: secret.valid
                title: secret.submitText; emphasis: true
                onTriggered: secret.accepted(field.text)
            }
            Button { title: "Cancel"; plain: true; onTriggered: secret.cancelled() }
        }
        onVisibleChanged: if (!visible) field.clear()
        onFieldVisibleChanged: if (visible && fieldVisible) Qt.callLater(field.forceActiveFocus)
        Component.onCompleted: if (fieldVisible) Qt.callLater(field.forceActiveFocus)
    }

    component Meter: Item {
        id: meter
        required property string symbol
        required property string title
        property real level: 0
        property bool muted: false
        property bool canMute: true
        property bool available: true
        signal moved(real value)
        signal muteRequested()
        width: parent.width; height: 39

        Label {
            id: levelText
            anchors.right: parent.right
            width: 43; height: parent.height
            horizontalAlignment: Text.AlignRight
            font.pixelSize: 11; color: Theme.muted
            text: meter.available ? root.pct(Math.min(1, Math.max(0, meter.level))) : "—"
        }
        Button {
            anchors.verticalCenter: parent.verticalCenter
            width: 36; height: 36
            title: meter.muted ? "Unmute" : "Mute"; symbol: meter.symbol; textVisible: false
            iconSize: 23; plain: true
            visible: meter.canMute; enabled: meter.available
            accent: meter.muted ? Theme.muted : Theme.primary
            onTriggered: meter.muteRequested()
        }
        Icon {
            x: 6; anchors.verticalCenter: parent.verticalCenter; size: 24
            name: meter.symbol; tint: meter.available ? Theme.primary : Theme.muted
            opacity: meter.available ? 1 : 0.55
            visible: !meter.canMute
        }
        Basic.Slider {
            id: slider
            x: 42; width: Math.max(0, levelText.x - x - 10); height: parent.height
            from: 0; to: 1
            enabled: meter.available
            value: Math.min(1, Math.max(0, meter.level))
            Accessible.name: meter.title
            onMoved: meter.moved(value)
            property real thumbX: visualPosition * (width - handle.width)
            Behavior on thumbX { enabled: !slider.pressed; NumberAnimation { duration: 110 } }
            background: Item {
                width: slider.width; height: 8
                y: (slider.height - height) / 2
                opacity: slider.enabled ? 1 : 0.55
                Rectangle {
                    width: slider.enabled ? Math.max(0, slider.thumbX - 4) : 0
                    height: parent.height; radius: Math.min(width, height) / 2
                    color: meter.muted ? Theme.muted : Theme.primary
                    Behavior on color { ColorAnimation { duration: 135 } }
                }
                Rectangle {
                    x: slider.enabled ? slider.thumbX + slider.handle.width + 4 : 0
                    width: Math.max(0, parent.width - x)
                    height: parent.height; radius: Math.min(width, height) / 2
                    color: Theme.raised
                }
            }
            handle: Rectangle {
                x: slider.thumbX
                y: (slider.height - height) / 2
                width: 5; height: slider.pressed || slider.activeFocus ? 26 : 22
                radius: 2.5; color: meter.muted ? Theme.muted : Theme.primary
                opacity: slider.enabled ? 1 : 0
                Behavior on height { NumberAnimation { duration: 105; easing.type: Easing.OutCubic } }
            }
        }
    }
    component OutputMeter: Meter {
        symbol: SystemState.volumeIcon
        title: "Volume"
        available: !!DeskControls.sink?.audio
        muted: DeskControls.sink?.audio?.muted ?? false
        level: DeskControls.sink?.audio?.volume ?? 0
        onMoved: value => { if (DeskControls.sink?.audio) DeskControls.sink.audio.volume = value }
        onMuteRequested: { if (DeskControls.sink?.audio) DeskControls.sink.audio.muted = !muted }
    }
    component InlineDetails: Label {
        width: parent.width; height: implicitHeight + 4
        color: Theme.muted; maximumLineCount: 3; wrapMode: Text.WordWrap
    }
    component InlineError: Note {
        color: Theme.primary
        Accessible.role: Accessible.AlertMessage
    }

    component NotificationFeed: Column {
        id: feed
        property int expandedId: 0
        readonly property var notices: Inbox.entries
        width: parent.width
        spacing: 7
        ListModel { id: noticeItems }
        function reconcile() {
            const ids = notices.map(entry => entry.id)
            for (let i = noticeItems.count - 1; i >= 0; i--)
                if (!ids.includes(noticeItems.get(i).entryId)) noticeItems.remove(i)
            for (let i = 0; i < ids.length; i++) {
                let found = i
                while (found < noticeItems.count && noticeItems.get(found).entryId !== ids[i]) found++
                if (found === noticeItems.count) noticeItems.insert(i, {entryId: ids[i]})
                else if (found !== i) noticeItems.move(found, i, 1)
            }
        }
        onNoticesChanged: reconcile()
        Component.onCompleted: reconcile()
        Repeater {
            model: noticeItems
            Item {
                id: notice
                required property int entryId
                readonly property var modelData: feed.notices.find(entry => entry.id === entryId) ?? ({})
                property bool appeared: false
                readonly property bool removing: Inbox.removingIds.includes(entryId)
                readonly property bool expanded: feed.expandedId === entryId
                width: feed.width
                height: removing || !appeared ? 0 : heading.height + (expanded ? details.implicitHeight + 8 : 0)
                opacity: removing || !appeared ? 0 : 1
                Component.onCompleted: Qt.callLater(() => { if (notice) notice.appeared = true })
                clip: true
                Behavior on height { NumberAnimation { duration: 165; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 115 } }
                NotificationCard {
                    id: heading
                    width: parent.width; height: implicitHeight
                    entry: notice.modelData
                    expanded: notice.expanded
                    enabled: !notice.removing
                    onActivated: feed.expandedId = notice.expanded ? 0 : notice.entryId
                    onDismissed: Inbox.dismiss(notice.modelData)
                }
                Column {
                    id: details
                    x: 67; y: heading.height; width: Math.max(0, parent.width - x - 16); spacing: 9
                    opacity: notice.expanded ? 1 : 0
                    visible: opacity > 0
                    enabled: notice.expanded
                    Behavior on opacity { NumberAnimation { duration: 115 } }
                    Label {
                        width: parent.width; height: implicitHeight + 8
                        text: Inbox.plainBody(notice.modelData.body)
                        maximumLineCount: 20; wrapMode: Text.Wrap
                        color: Theme.muted
                    }
                    Flow {
                        width: parent.width; spacing: 7
                        Repeater {
                            model: notice.modelData.actions || []
                            Button {
                                required property var modelData
                                title: modelData.text || "Open"
                                width: parent ? Math.min(parent.width, implicitWidth) : implicitWidth
                                onTriggered: modelData.invoke()
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: wifiTools
        Row {
            width: parent.width; spacing: 8
            Heading {
                width: Math.max(0, parent.width - wifiToggle.width - 8)
                height: wifiToggle.height
                text: DeskControls.wifiScanning ? "Looking for networks…"
                    : DeskControls.wifiOn ? "Networks" : "Wi-Fi"
            }
            Switch {
                id: wifiToggle
                name: "Wi-Fi"; checked: DeskControls.wifiOn; enabled: DeskControls.wifiAvailable
                onToggled: DeskControls.toggleWifi()
            }
        }
    }

    Component {
        id: wifi
        Page {
            Note { visible: !DeskControls.wifiOn; text: "Turn on Wi-Fi to see nearby networks." }
            Column {
                width: parent.width
                Repeater {
                    model: DeskControls.wifiOn ? wifiItems : null
                    Accordion {
                        id: network
                        required property var entry
                        required property int index
                        separator: index < wifiItems.count - 1
                        device: entry
                        title: entry?.name ?? ""
                        symbol: "wifi"
                        connected: entry?.connected ?? false
                        value: entry ? root.pct(entry.signalStrength) : ""
                        readonly property bool target: entry && DeskControls.wifiTarget === entry
                        readonly property string operation: target ? DeskControls.wifiOperation : ""
                        readonly property bool asking: target && DeskControls.wifiNeedsSecret
                        detail: operation === "forget" ? "Removing profile…" : operation === "disconnect" ||
                            entry?.state === ConnectionState.Disconnecting ? "Disconnecting…" : operation === "connect" ||
                            entry?.state === ConnectionState.Connecting ? "Connecting…" : asking ? "Password required" :
                            ""
                        actions: Column {
                            spacing: 9
                            InlineDetails {
                                text: root.wifiSecurity(network.entry?.security)
                                    + (network.entry?.device?.name ? "  ·  " + network.entry.device.name : "")
                            }
                            InlineError {
                                visible: network.target && !!DeskControls.wifiError
                                text: DeskControls.wifiError
                            }
                            Secret {
                                width: parent.width
                                visible: network.asking
                                prompt: "Password for " + network.title
                                minLength: 8
                                onAccepted: value => DeskControls.sendWifiSecret(value)
                                onCancelled: DeskControls.wifiNeedsSecret = false
                            }
                            Secret {
                                width: parent.width
                                visible: network.pendingConfirmation
                                prompt: "Forget the saved profile for " + network.title + "?"
                                fieldVisible: false
                                submitText: "Forget network"
                                onAccepted: {
                                    network.pendingConfirmation = false
                                    DeskControls.runWifi(network.entry, "forget")
                                }
                                onCancelled: network.pendingConfirmation = false
                            }
                            Column {
                                width: parent.width; spacing: 4
                                visible: !network.pendingConfirmation && !network.asking && !network.operation
                                    && !network.entry?.stateChanging
                                Button {
                                    width: parent.width; height: 37
                                    title: network.connected ? "Disconnect" : "Connect"; emphasis: true
                                    enabled: !DeskControls.wifiOperation
                                    onTriggered: DeskControls.runWifi(network.entry, network.connected ? "disconnect" : "connect")
                                }
                                Button {
                                    width: parent.width; height: 37
                                    title: "Forget network"; plain: true
                                    visible: !!network.entry?.known; enabled: !DeskControls.wifiOperation
                                    onTriggered: network.pendingConfirmation = true
                                }
                            }
                        }
                    }
                }
            }
            Note {
                visible: DeskControls.wifiOn && !DeskControls.wifiScanning && !wifiItems.count
                text: "No nearby networks found."
            }
        }
    }

    Component {
        id: bluetoothTools
        Row {
            width: parent.width; spacing: 8
            Heading {
                width: Math.max(0, parent.width - (scan.visible ? scan.width + 8 : 0) - bluetoothToggle.width - 8)
                height: bluetoothToggle.height
                text: DeskControls.scanning ? "Searching…" : DeskControls.adapter?.enabled
                    ? "Devices" : "Bluetooth"
            }
            Button {
                id: scan
                title: DeskControls.scanning ? "Stop" : "Scan"; symbol: "scan"
                height: 32; anchors.verticalCenter: parent.verticalCenter
                visible: !!DeskControls.adapter?.enabled
                onTriggered: DeskControls.toggleScan()
            }
            Switch {
                id: bluetoothToggle
                name: "Bluetooth"; checked: !!DeskControls.adapter?.enabled; enabled: !!DeskControls.adapter
                onToggled: DeskControls.toggleBluetooth()
            }
        }
    }

    Component {
        id: bluetooth
        Page {
            Note { visible: !DeskControls.adapter?.enabled; text: "Turn on Bluetooth to see devices." }
            Column {
                width: parent.width
                Repeater {
                    model: DeskControls.adapter?.enabled ? blueItems : null
                    Accordion {
                        id: peripheral
                        required property var entry
                        required property int index
                        separator: index < blueItems.count - 1
                        device: entry
                        title: entry?.name ?? ""
                        symbol: root.bluetoothIcon(entry)
                        connected: entry?.connected ?? false
                        value: entry?.batteryAvailable ? root.pct(entry.battery) : ""
                        readonly property bool target: entry && DeskControls.bluetoothTarget === entry
                        readonly property string operation: target ? DeskControls.bluetoothOperation : ""
                        readonly property bool pairing: entry && DeskControls.pairTarget === entry
                        readonly property bool paired: !!(entry?.paired || entry?.bonded)
                        readonly property bool trusted: entry?.trusted ?? false
                        readonly property bool transitioning: entry?.state === BluetoothDeviceState.Connecting
                            || entry?.state === BluetoothDeviceState.Disconnecting
                        detail: operation === "pair" ? "Pairing…" : operation === "remove" ? "Removing…" :
                            operation === "trust" || operation === "untrust" ? "Updating trust…" :
                            operation === "disconnect" || entry?.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…" :
                            operation === "connect" || entry?.state === BluetoothDeviceState.Connecting ? "Connecting…" :
                            ""
                        actions: Column {
                            spacing: 9
                            InlineDetails {
                                text: [peripheral.entry?.address, peripheral.paired ? "Paired" : "Unpaired",
                                    peripheral.trusted ? "Trusted" : "Untrusted"].filter(Boolean).join("  ·  ")
                            }
                            InlineError {
                                visible: peripheral.target && !!DeskControls.bluetoothError
                                text: DeskControls.bluetoothError
                            }
                            Secret {
                                width: parent.width
                                visible: peripheral.pairing
                                readonly property string kind: DeskControls.pairPrompt
                                prompt: kind === "confirm" ? (DeskControls.pairCode ? "Confirm this code on both devices  " + DeskControls.pairCode : "Allow this device to pair?")
                                    : kind === "display" ? "Enter this code on the device  " + DeskControls.pairCode
                                    : kind === "pin" || kind === "passkey" ? "Enter the code shown on the device"
                                    : "Waiting for the device…"
                                fieldVisible: kind === "pin" || kind === "passkey"
                                numeric: kind === "passkey"; password: false
                                maxLength: numeric ? 6 : 16
                                canAccept: kind === "confirm" || fieldVisible
                                submitText: "Pair"
                                onAccepted: value => DeskControls.respondPair(value)
                                onCancelled: DeskControls.cancelPair()
                            }
                            Secret {
                                width: parent.width
                                visible: peripheral.pendingConfirmation
                                prompt: "Remove " + peripheral.title + " from this computer?"
                                fieldVisible: false
                                submitText: "Remove device"
                                onAccepted: {
                                    peripheral.pendingConfirmation = false
                                    DeskControls.runBluetooth(peripheral.entry, "remove")
                                }
                                onCancelled: peripheral.pendingConfirmation = false
                            }
                            Column {
                                width: parent.width; spacing: 4
                                visible: !peripheral.pendingConfirmation && !peripheral.operation && !peripheral.transitioning
                                enabled: !DeskControls.bluetoothOperation
                                Button {
                                    width: parent.width; height: 37
                                    title: peripheral.connected ? "Disconnect" : "Connect"; emphasis: true
                                    visible: peripheral.connected || peripheral.paired
                                    onTriggered: DeskControls.runBluetooth(peripheral.entry, peripheral.connected ? "disconnect" : "connect")
                                }
                                Button {
                                    width: parent.width; height: 37
                                    title: "Pair"; emphasis: !peripheral.connected
                                    visible: !peripheral.paired
                                    onTriggered: DeskControls.runBluetooth(peripheral.entry, "pair")
                                }
                                Button {
                                    width: parent.width; height: 37
                                    title: peripheral.trusted ? "Untrust" : "Trust"; plain: true
                                    visible: peripheral.connected || peripheral.paired || peripheral.trusted
                                    onTriggered: DeskControls.runBluetooth(peripheral.entry, peripheral.trusted ? "untrust" : "trust")
                                }
                                Button {
                                    width: parent.width; height: 37
                                    title: "Remove device"; plain: true
                                    visible: peripheral.connected || peripheral.paired || peripheral.trusted
                                    onTriggered: peripheral.pendingConfirmation = true
                                }
                            }
                        }
                    }
                }
            }
            Note {
                visible: !!DeskControls.adapter?.enabled && !DeskControls.scanning && !blueItems.count
                text: "Start a scan to find nearby Bluetooth devices."
            }
        }
    }

}
