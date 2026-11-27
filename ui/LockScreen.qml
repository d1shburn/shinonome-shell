pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import "../services"

WlSessionLock {
    id: lock
    readonly property string username: Quickshell.env("USER") || Quickshell.env("LOGNAME")
    property string response: ""
    property bool hasResponse: false
    property string hint: ""

    function engage() {
        if (locked) return true
        if (!username) return false
        hint = ""
        locked = true
        return locked
    }

    function authenticate(value) {
        if (!secure || !value.length) return
        hint = ""
        if (pam.active) {
            if (pam.responseRequired) pam.respond(value)
            return
        }
        response = value
        hasResponse = true
        if (!pam.start()) {
            response = ""
            hasResponse = false
            hint = "Authentication is unavailable."
        }
    }

    property PamContext authentication: PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "system-auth"
        user: lock.username
        onPamMessage: {
            if (!responseRequired) {
                if (messageIsError) lock.hint = message
                return
            }
            if (lock.hasResponse) {
                const value = lock.response
                lock.response = ""
                lock.hasResponse = false
                respond(value)
            } else lock.hint = message
        }
        onCompleted: result => {
            lock.response = ""
            lock.hasResponse = false
            if (result === PamResult.Success && lock.secure) lock.locked = false
            else lock.hint = result === PamResult.Failed ? "Incorrect password. Try again."
                : result === PamResult.MaxTries ? "Too many attempts. Try again later."
                : "Authentication is unavailable."
        }
    }

    WlSessionLockSurface {
        color: /^#[0-9a-f]{6}$/i.test(Theme.wallpaper) ? Theme.wallpaper : Theme.surface
        Image {
            id: background
            anchors.fill: parent
            source: Theme.wallpaper.startsWith("/") ? "file://" + encodeURI(Theme.wallpaper).replace(/#/g, "%23") : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 230; easing.type: Easing.OutCubic } }
        }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }
        SystemClock { id: clock; precision: SystemClock.Minutes }
        Column {
            id: view
            anchors.centerIn: parent
            width: Math.min(340, parent.width - 36)
            spacing: 12
            readonly property bool waiting: pam.active && !pam.responseRequired
            onWaitingChanged: if (!waiting) Qt.callLater(password.forceActiveFocus)
            Label {
                width: parent.width; height: 82
                text: Qt.formatTime(clock.date, "HH:mm")
                font.pixelSize: 68; font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter; color: Theme.white
            }
            Label {
                width: parent.width; height: 25; horizontalAlignment: Text.AlignHCenter
                text: Qt.locale("en_GB").toString(clock.date, "dddd, d MMMM")
                font.pixelSize: 16; color: Theme.white
            }
            Rectangle {
                width: parent.width; height: 60; radius: 19
                color: password.activeFocus ? Theme.low : Theme.surface
                Behavior on color { ColorAnimation { duration: 140 } }
                Icon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: "lock"; size: 19; tint: Theme.primary }
                TextInput {
                    id: password
                    x: 47; width: parent.width - x - 59; height: parent.height
                    enabled: !view.waiting; focus: true
                    echoMode: TextInput.Password; passwordCharacter: "•"; passwordMaskDelay: 0
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    font.family: Theme.family; font.pixelSize: 18; font.letterSpacing: 5; color: Theme.ink
                    selectionColor: Theme.selection; verticalAlignment: TextInput.AlignVCenter; clip: true
                    Accessible.name: "Password"
                    function submit() {
                        if (!enabled || !lock.secure || !text.length) return
                        const value = text
                        clear()
                        lock.authenticate(value)
                    }
                    onAccepted: { enterFeedback.restart(); password.submit() }
                }
                Label {
                    x: password.x; width: password.width; height: parent.height
                    visible: !password.text
                    text: view.waiting ? "Unlocking…" : "Password"
                    color: Theme.muted
                }
                Rectangle {
                    id: submitSurface
                    anchors.right: parent.right; anchors.rightMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40; height: 40; radius: 13
                    color: submit.enabled ? Theme.primary : Theme.raised
                    Behavior on color { ColorAnimation { duration: 140 } }
                    HitArea {
                        id: submit
                        anchors.fill: parent; feedbackRadius: 13
                        description: "Unlock"
                        enabled: password.enabled && lock.secure && password.text.length > 0
                        onClicked: { enterFeedback.restart(); password.submit() }
                    }
                    Icon { anchors.centerIn: parent; name: "back"; size: 18; rotation: 180; smoothTransform: true; tint: submit.enabled ? Theme.onPrimary : Theme.muted }
                    SequentialAnimation {
                        id: enterFeedback
                        NumberAnimation { target: submitSurface; property: "scale"; to: 0.91; duration: 65; easing.type: Easing.OutCubic }
                        NumberAnimation { target: submitSurface; property: "scale"; to: 1; duration: 115; easing.type: Easing.OutCubic }
                    }
                }
            }
            Label {
                width: parent.width; height: 34; horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 2; wrapMode: Text.Wrap
                text: lock.hint; color: Theme.white
            }
        }
    }
}
