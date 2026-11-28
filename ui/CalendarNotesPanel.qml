pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import "../services"

Surface {
    id: panel
    required property date day
    property string editorId: ""
    readonly property string dayKey: CalendarNotes.dayKey(day)
    readonly property var entries: CalendarNotes.days.get(dayKey) ?? []
    readonly property var note: entries.find(entry => entry.id === editorId)
    property bool loading: false
    height: content.height + 24
    color: Theme.low
    radius: 16

    function flush() {
        if (!autosave.running || !editorId) return
        autosave.stop()
        CalendarNotes.edit(editorId, {title: heading.text, body: body.text})
    }
    function select(id) {
        if (id === editorId) return
        flush()
        editorId = id
        loading = true
        heading.text = note?.title ?? ""
        body.text = note?.body ?? ""
        loading = false
    }
    onDayKeyChanged: select("")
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
            visible: panel.entries.length === 0 || !!CalendarNotes.error
            width: parent.width; height: 27
            text: CalendarNotes.error || "No notes for this day"
            color: Theme.muted
        }
        Repeater {
            model: panel.entries
            Action {
                required property var modelData
                width: content.width
                selected: panel.editorId === modelData.id
                text: (modelData.done ? "✓  " : "") + (modelData.title || "Untitled note")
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
                width: parent.width; height: 86
                clip: true
                background: Surface { color: Theme.surface; radius: 10 }
                Basic.TextArea {
                    id: body
                    font.family: Theme.family
                    color: Theme.ink
                    placeholderTextColor: Theme.muted
                    placeholderText: "Write a note…"
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    onTextChanged: if (!panel.loading && panel.editorId && visible) autosave.restart()
                }
            }
            Row {
                spacing: 6
                Action {
                    text: panel.note?.done ? "Mark pending" : "Mark done"
                    onClicked: CalendarNotes.edit(panel.editorId, {done: !panel.note.done})
                }
                Action {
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
        height: 33
        implicitWidth: Math.max(48, caption.implicitWidth + 20)
        contentItem: Label {
            id: caption
            text: button.text
            font.pixelSize: 12
            color: button.selected || button.activeFocus ? Theme.primary : Theme.ink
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
        placeholderTextColor: Theme.muted
        selectByMouse: true
        background: Surface {
            width: field.width; height: field.height; radius: 9
            color: Theme.surface; border.width: field.activeFocus ? 1 : 0; border.color: Theme.primary
        }
    }
}
