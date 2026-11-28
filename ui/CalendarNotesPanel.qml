pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import "../services"

Surface {
    id: panel
    required property date day
    property string editorId: ""
    property var reminder: null
    readonly property string dayKey: CalendarNotes.dayKey(day)
    readonly property var entries: CalendarNotes.days.get(dayKey) ?? []
    readonly property var note: entries.find(entry => entry.id === editorId)
    property bool loading: false
    property string reminderError: ""
    readonly property color selectionFill: Theme.mix(Theme.surface, Theme.primary, 0.28)
    height: content.height + 24
    color: Theme.low
    radius: 16

    function flush() {
        if (!autosave.running || !editorId) return
        autosave.stop()
        CalendarNotes.edit(editorId, {title: heading.text, body: body.text})
    }
    function showReminder(snapshot) {
        select("")
        reminder = snapshot
    }
    function clearMissingEditor() {
        if (!note && editorId) select("")
    }
    function select(id) {
        reminder = null
        if (id === editorId) return
        flush()
        editorId = id
        loading = true
        heading.text = note?.title ?? ""
        body.text = note?.body ?? ""
        const due = note?.due ? new Date(note.due * 1000) : null
        dateField.text = due ? CalendarNotes.dayKey(due) : dayKey
        timeField.text = due ? Qt.formatTime(due, "HH:mm") : ""
        reminderError = ""
        loading = false
    }
    function setReminder() {
        const date = /^(\d{4})-(\d{2})-(\d{2})$/.exec(dateField.text)
        const time = /^(\d{2}):(\d{2})$/.exec(timeField.text)
        if (date && time) {
            const value = new Date(Number(date[1]), Number(date[2]) - 1, Number(date[3]), Number(time[1]), Number(time[2]))
            if (CalendarNotes.dayKey(value) === dateField.text && Qt.formatTime(value, "HH:mm") === timeField.text
                && value.getTime() > Date.now()) {
                CalendarNotes.edit(editorId, {due: Math.floor(value.getTime() / 1000), done: false})
                reminderError = ""
                return
            }
        }
        reminderError = "Enter a future date and time."
    }

    onDayKeyChanged: select("")
    onNoteChanged: Qt.callLater(clearMissingEditor)
    Component.onDestruction: flush()
    Connections {
        target: CalendarNotes
        function onCreated(id) {
            if (!panel.entries.some(entry => entry.id === id)) return
            panel.select(id)
            heading.forceActiveFocus()
        }
    }
    Timer {
        id: autosave
        interval: 180
        onTriggered: if (panel.editorId) CalendarNotes.edit(panel.editorId, {title: heading.text, body: body.text})
    }

    Column {
        id: content
        x: 12; y: 12; width: parent.width - 24; spacing: 8
        Item {
            width: parent.width; height: 33
            Label {
                width: parent.width - add.width - 8; height: parent.height
                text: "Notes"; font.pixelSize: 16; font.weight: Font.DemiBold
            }
            Action {
                id: add
                anchors.right: parent.right
                text: "Add note"
                enabled: CalendarNotes.ready
                onClicked: CalendarNotes.create(panel.dayKey)
            }
        }
        Label {
            visible: (panel.entries.length === 0 && !panel.reminder) || !!CalendarNotes.error
            width: parent.width; height: 27
            text: CalendarNotes.error || "No notes for this day"
            color: Theme.muted
        }
        Column {
            visible: !!panel.reminder
            width: parent.width; spacing: 4
            Label {
                width: parent.width; height: 25
                text: panel.reminder?.title || "Calendar reminder"
                font.weight: Font.DemiBold
            }
            Label {
                visible: !!text
                width: parent.width
                text: panel.reminder?.body ?? ""
                wrapMode: Text.Wrap
                maximumLineCount: 200
                color: Theme.muted
            }
        }
        Repeater {
            model: panel.entries
            Action {
                required property var modelData
                width: content.width
                selected: panel.editorId === modelData.id
                text: (modelData.done ? "✓  " : "") + (modelData.title || "Untitled note")
                    + (modelData.due ? "  ·  " + Qt.formatDateTime(new Date(modelData.due * 1000), "dd MMM · HH:mm") : "")
                onClicked: panel.select(selected ? "" : modelData.id)
            }
        }
        Column {
            visible: !!panel.note
            width: parent.width; spacing: 7
            Field {
                id: heading
                width: parent.width
                placeholderText: "Title"
                onTextEdited: if (!panel.loading) autosave.restart()
            }
            Basic.ScrollView {
                id: editorScroll
                width: parent.width; height: 86
                clip: true
                background: Surface { width: editorScroll.width; height: editorScroll.height; color: Theme.surface; radius: 10 }
                Basic.TextArea {
                    id: body
                    font.family: Theme.family
                    font.pixelSize: 13
                    color: Theme.ink
                    selectionColor: panel.selectionFill
                    selectedTextColor: Theme.ink
                    placeholderTextColor: Theme.muted
                    placeholderText: "Write a note…"
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    onTextChanged: if (!panel.loading && panel.editorId && visible) autosave.restart()
                }
            }
            Label {
                width: parent.width; height: 21
                text: panel.note?.due ? "Reminder · " + Qt.formatDateTime(new Date(panel.note.due * 1000), "dd MMM yyyy · HH:mm") : "Reminder"
                color: Theme.muted
            }
            Row {
                width: parent.width; spacing: 6
                Field { id: dateField; width: 112; placeholderText: "YYYY-MM-DD"; Accessible.name: "Reminder date" }
                Field { id: timeField; width: 72; placeholderText: "HH:MM"; Accessible.name: "Reminder time" }
                Action { text: "Set"; onClicked: panel.setReminder() }
                Action {
                    text: "Clear"; visible: !!panel.note?.due
                    onClicked: CalendarNotes.edit(panel.editorId, {due: 0})
                }
            }
            Label {
                visible: !!panel.reminderError
                width: parent.width; height: 20
                text: panel.reminderError; color: Theme.primary
            }
            Row {
                spacing: 6
                Action {
                    symbol: "check"
                    text: panel.note?.done ? "Mark pending" : "Mark done"
                    onClicked: CalendarNotes.edit(panel.editorId, {done: !panel.note.done})
                }
                Action {
                    symbol: "delete"
                    text: "Delete note"
                    onClicked: {
                        const id = panel.editorId
                        autosave.stop()
                        panel.select("")
                        CalendarNotes.remove(id)
                    }
                }
            }
        }
    }

    component Action: Basic.Button {
        id: button
        property bool selected: false
        property string symbol: ""
        height: 33
        implicitWidth: Math.max(48, caption.implicitWidth + (symbol ? 41 : 20))
        contentItem: Item {
            Icon {
                x: 3; anchors.verticalCenter: parent.verticalCenter
                visible: !!button.symbol; name: button.symbol; size: 14; tint: Theme.primary
            }
            Label {
                id: caption
                x: button.symbol ? 22 : 3
                width: parent.width - x - 3; height: parent.height
                text: button.text; font.pixelSize: 12
                color: button.selected || button.activeFocus ? Theme.primary : Theme.ink
            }
        }
        background: Surface {
            width: button.width; height: button.height; radius: 9
            color: button.selected || button.down ? Theme.selection : button.hovered ? Theme.hover : Theme.raised
        }
    }
    component Field: Basic.TextField {
        id: field
        height: 34
        font.family: Theme.family
        font.pixelSize: 12
        color: Theme.ink
        selectionColor: panel.selectionFill
        selectedTextColor: Theme.ink
        placeholderTextColor: Theme.muted
        selectByMouse: true
        background: Surface {
            width: field.width; height: field.height; radius: 9
            color: Theme.surface; border.width: field.activeFocus ? 1 : 0; border.color: Theme.primary
        }
    }
}
