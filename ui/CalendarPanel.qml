pragma ComponentBehavior: Bound
import QtQuick
import "../services"

FocusScope {
    id: root
    required property bool opened
    required property date today
    implicitWidth: 460
    property bool notesOpen: false
    implicitHeight: viewport.contentHeight
    Behavior on implicitHeight { NumberAnimation { duration: 185; easing.type: Easing.OutCubic } }
    focus: true
    clip: true

    readonly property var english: Qt.locale("en_GB")
    readonly property var weekdays: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    readonly property int todayMonth: monthOf(today)
    readonly property date firstDay: {
        const first = dateAt(displayedMonth, 1)
        return dateAt(displayedMonth, 1 - (first.getDay() + 6) % 7)
    }
    property date selected: today
    property int requestedMonth: todayMonth
    property int displayedMonth: requestedMonth
    property int direction: 1
    property real reveal: 1

    onOpenedChanged: if (opened) {
        monthChange.stop()
        selected = today
        requestedMonth = todayMonth
        displayedMonth = todayMonth
        reveal = 1
        notesOpen = false
        viewport.contentY = 0
        Qt.callLater(openRequestedNote)
    }

    function openRequestedNote() {
        if (!opened || !CalendarNotes.requestedId) return
        const note = CalendarNotes.notes.find(entry => entry.id === CalendarNotes.requestedId)
        if (!note) return
        const parts = note.day.split("-").map(Number)
        choose(new Date(parts[0], parts[1] - 1, parts[2], 12))
        notesOpen = true
        CalendarNotes.requestedId = ""
        Qt.callLater(() => notes.select(note.id))
    }
    Connections {
        target: CalendarNotes
        function onRequestedIdChanged() { if (CalendarNotes.requestedId) Qt.callLater(root.openRequestedNote) }
    }

    function monthOf(date) {
        return date.getFullYear() * 12 + date.getMonth()
    }
    function dateAt(month, day) {
        const date = new Date(2000, 0, 1, 12)
        date.setFullYear(Math.floor(month / 12), month % 12, day)
        return date
    }
    function sameDay(a, b) {
        return monthOf(a) === monthOf(b) && a.getDate() === b.getDate()
    }
    function dayAt(index) {
        return dateAt(monthOf(firstDay), firstDay.getDate() + index)
    }
    function browse(month) {
        if (month === requestedMonth) return
        requestedMonth = month
        if (!monthChange.running && displayedMonth !== requestedMonth) monthChange.start()
    }
    function choose(date) {
        selected = date
        browse(monthOf(date))
    }
    function moveDay(offset) {
        const origin = monthOf(selected) === requestedMonth ? selected : dateAt(requestedMonth, 1)
        choose(dateAt(monthOf(origin), origin.getDate() + offset))
    }

    Keys.onPressed: event => {
        if (!opened) return
        switch (event.key) {
        case Qt.Key_Left: moveDay(-1); break
        case Qt.Key_Right: moveDay(1); break
        case Qt.Key_Up: moveDay(-7); break
        case Qt.Key_Down: moveDay(7); break
        case Qt.Key_PageUp: browse(requestedMonth - 1); break
        case Qt.Key_PageDown: browse(requestedMonth + 1); break
        case Qt.Key_Return: case Qt.Key_Enter: notesOpen = true; break
        case Qt.Key_Home: choose(today); break
        default: return
        }
        event.accepted = true
    }
    SequentialAnimation {
        id: monthChange
        NumberAnimation { target: root; property: "reveal"; to: 0; duration: 75; easing.type: Easing.InQuad }
        ScriptAction {
            script: {
                root.direction = root.requestedMonth > root.displayedMonth ? 1 : -1
                root.displayedMonth = root.requestedMonth
            }
        }
        NumberAnimation { target: root; property: "reveal"; to: 1; duration: 145; easing.type: Easing.OutCubic }
        onFinished: if (root.displayedMonth !== root.requestedMonth) start()
    }

    Rectangle {
        anchors.fill: parent
        radius: 25
        color: Theme.surface
        Behavior on color { ColorAnimation { duration: 145 } }
    }
    Flickable {
        id: viewport
        anchors.fill: parent
        contentWidth: width; contentHeight: layout.y + layout.height + 18
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        flickableDirection: Flickable.VerticalFlick
        Column {
            id: layout
            x: 20; y: 16; width: parent.width - 40
            spacing: 10

            Item {
                width: parent.width; height: 70
                Label {
                    id: numeral
                    x: 1; y: 2; width: 68; height: 62
                    text: String(root.selected.getDate()).padStart(2, "0")
                    font.pixelSize: 44; font.weight: Font.DemiBold
                    color: Theme.primary
                }
                Label {
                    x: numeral.width + 15; y: 10; height: 26
                    width: Math.max(0, todayButton.x - x - 8)
                    text: root.english.toString(root.selected, "dddd")
                    font.pixelSize: 17; font.weight: Font.DemiBold
                }
                Label {
                    x: numeral.width + 15; y: 37; height: 21
                    width: Math.max(0, todayButton.x - x - 8)
                    text: root.english.toString(root.selected, "MMMM yyyy")
                    color: Theme.muted
                }
                Surface {
                    id: todayButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 76; height: 38; radius: 12
                    color: Theme.low
                    activeFocusOnTab: true
                    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.choose(root.today) }
                    Keys.onSpacePressed: event => { if (!event.isAutoRepeat) root.choose(root.today) }
                    HitArea {
                        anchors.fill: parent; description: "Today"
                        feedbackRadius: todayButton.radius
                        feedbackColor: Theme.hover; hoverOpacity: 0.65
                        onClicked: root.choose(root.today)
                    }
                    Label {
                        anchors.centerIn: parent; text: "Today"
                        color: todayButton.activeFocus ? Theme.primary : Theme.ink
                    }
                }
            }
            Rectangle { width: parent.width; height: 1; color: Theme.raised }
            Item {
                width: parent.width; height: 44
                Label {
                    anchors.left: parent.left; anchors.leftMargin: 4
                    anchors.right: arrows.left; anchors.rightMargin: 8
                    height: parent.height
                    text: root.english.toString(root.dateAt(root.displayedMonth, 1), "MMMM yyyy")
                    font.pixelSize: 19; font.weight: Font.DemiBold
                }
                Row {
                    id: arrows
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter; spacing: 7
                    MonthStep { description: "Previous month"; offset: -1 }
                    MonthStep { description: "Next month"; offset: 1 }
                }
            }
            Column {
                id: calendar
                width: parent.width
                readonly property int step: Math.floor(width / 7)
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    Repeater {
                        model: root.weekdays
                        Label {
                            required property string modelData
                            width: calendar.step; height: 27
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData; color: Theme.muted; font.pixelSize: 12
                        }
                    }
                }
                Item {
                    width: parent.width; height: 6 * 39
                    Grid {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: root.direction * (1 - root.reveal) * 9
                        columns: 7
                        opacity: root.reveal
                        enabled: root.reveal > 0.65
                        Repeater {
                            model: 42
                            Item {
                                id: day
                                required property int index
                                readonly property date date: root.dayAt(index)
                                readonly property bool isToday: root.sameDay(date, root.today)
                                readonly property bool isSelected: root.sameDay(date, root.selected)
                                readonly property bool inMonth: root.monthOf(date) === root.displayedMonth
                                width: calendar.step; height: 39

                                Rectangle {
                                    id: dateFill
                                    anchors.centerIn: parent
                                    width: Math.min(41, day.width - 2); height: 35; radius: 12
                                    color: day.isToday ? Theme.primary : day.isSelected ? Theme.selection : "transparent"
                                    border.width: day.isSelected && !day.isToday ? 1 : 0
                                    border.color: Theme.primary
                                    scale: pointer.pressed ? 0.92 : 1
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                }
                                HitArea {
                                    id: pointer
                                    anchors.centerIn: parent; width: day.width; height: day.height
                                    circle: Math.min(dateFill.height, dateFill.width); feedbackColor: day.isToday ? Theme.onPrimary : Theme.hover
                                    hoverOpacity: day.isToday ? 0.10 : 0.63
                                    pressOpacity: day.isToday ? 0.18 : 0.80
                                    feedbackRadius: 12
                                    description: root.english.toString(day.date, "dddd, dd MMMM yyyy")
                                    onClicked: { root.choose(day.date); root.notesOpen = true }
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: dateFill.bottom; anchors.bottomMargin: 3
                                    width: 4; height: 4; radius: 2
                                    color: day.isToday ? Theme.onPrimary : Theme.primary
                                    visible: CalendarNotes.days.has(CalendarNotes.dayKey(day.date))
                                }
                                Label {
                                    anchors.centerIn: parent
                                    text: day.date.getDate()
                                    color: day.isToday ? Theme.onPrimary
                                        : day.isSelected ? Theme.primary : day.inMonth ? Theme.ink : Theme.muted
                                    font.pixelSize: 15
                                    font.weight: day.isToday || day.isSelected ? Font.DemiBold : Font.Medium
                                }
                            }
                        }
                    }
                }
            }
            CalendarNotesPanel {
                id: notes
                width: parent.width
                opacity: root.notesOpen ? 1 : 0
                visible: opacity > 0
                enabled: root.notesOpen
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                day: root.selected
                onVisibleChanged: if (!visible) flush()
            }
        }
    }

    component MonthStep: Surface {
        id: step
        required property string description
        required property int offset
        width: 40; height: 36; radius: 11
        color: Theme.low
        activeFocusOnTab: true
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) root.browse(root.requestedMonth + offset) }
        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) root.browse(root.requestedMonth + offset) }
        HitArea {
            anchors.fill: parent; description: step.description
            feedbackRadius: step.radius; feedbackColor: Theme.hover; hoverOpacity: 0.65
            onClicked: root.browse(root.requestedMonth + step.offset)
        }
        Icon {
            anchors.centerIn: parent; name: "back"; size: 18
            rotation: step.offset > 0 ? 180 : 0
            tint: step.activeFocus ? Theme.primary : Theme.ink
        }
    }
}
