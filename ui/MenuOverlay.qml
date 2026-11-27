import QtQuick

// One surface handles dismissal while the card animates independently.
FocusScope {
    id: root
    required property bool open
    property bool showCard: true
    required property real anchorRight
    required property real anchorBottom
    property int cardWidth: 250
    property real cardHeight: 0
    property int cardOrigin: Item.TopRight
    readonly property bool active: open || reveal > 0
    property real reveal: open && showCard ? 1 : 0
    default property alias content: card.data
    signal dismissRequested()

    Behavior on reveal {
        NumberAnimation {
            duration: root.open ? 190 : 135
            easing.type: root.open ? Easing.OutCubic : Easing.InQuad
        }
    }
    function focusCard() {
        if (open && showCard) forceActiveFocus()
    }
    onOpenChanged: Qt.callLater(focusCard)
    onShowCardChanged: Qt.callLater(focusCard)
    Keys.onEscapePressed: root.dismissRequested()

    MouseArea {
        anchors.fill: parent
        enabled: root.open
        acceptedButtons: Qt.AllButtons
        onClicked: root.dismissRequested()
        onWheel: event => event.accepted = true
    }
    Item {
        id: card
        x: Math.max(6, Math.min(root.width - width - 6, root.anchorRight - width))
        y: Math.max(6, Math.min(root.height - height - 6, root.anchorBottom)) + (1 - root.reveal) * (root.cardOrigin === Item.Bottom ? 9 : -9)
        width: Math.min(root.cardWidth, Math.max(0, root.width - 12))
        height: root.cardHeight
        opacity: root.reveal
        transformOrigin: root.cardOrigin
        scale: 0.982 + 0.018 * root.reveal
        visible: opacity > 0
        enabled: root.open && root.showCard

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: event => event.accepted = true
        }
    }
}
