pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Basic
import "../services"

FocusScope {
    id: root
    property bool opened: false
    property var items: []
    property string currentId: ""
    property int expectedList: 0
    property int expectedOpen: 0
    property bool loading: false
    property bool dirty: false
    property bool confirming: false
    property bool choosingLink: false
    property string statusText: ""
    property bool currentPinned: false
    property double currentModified: 0
    readonly property color selectionFill: Theme.mix(Theme.surface, Theme.primary, 0.28)
    readonly property bool narrow: width < 570

    FontLoader { id: notesIcons; source: "../assets/MaterialSymbolsRounded-Notes.ttf" }
    readonly property var notesGlyphs: ["note_add", "description", "format_bold", "format_italic", "format_underlined",
        "strikethrough_s", "format_h1", "format_h2", "format_h3", "format_list_bulleted", "format_list_numbered",
        "check_box", "format_quote", "code", "link"]
    onOpenedChanged: if (opened) refresh(); else save()
    Component.onDestruction: save()

    function refresh() { expectedList = NotesStore.request("list", {query: search.text}) }
    function save() {
        if (!dirty || !currentId) return
        autosave.stop()
        const html = editor.text
        const plain = editor.getText(0, editor.length)
        NotesStore.request("save", {id: currentId, title: title.text, html, plain})
        dirty = false
        statusText = "Saving…"
    }
    function changed() {
        if (loading || !currentId) return
        dirty = true
        statusText = "Editing"
        autosave.restart()
    }
    function openNote(id) {
        if (id === currentId) return
        save()
        expectedOpen = NotesStore.request("open", {id})
    }
    function load(note) {
        loading = true
        currentId = note?.id ?? ""
        title.text = note?.title ?? ""
        editor.text = note?.html ?? ""
        editor.transactions = []
        currentPinned = note?.pinned ?? false
        currentModified = note?.modified ?? 0
        confirming = false
        choosingLink = false
        statusText = note ? "Saved" : ""
        dirty = false
        loading = false
    }
    function createNote() {
        save()
        expectedOpen = NotesStore.request("create")
    }
    function removeNote() {
        if (!confirming) { confirming = true; return }
        autosave.stop()
        NotesStore.request("delete", {id: currentId})
        load(null)
    }

    Connections {
        target: NotesStore
        function onReply(result) {
            if (result.error) {
                root.statusText = "Could not save or load notes"
                if (result.sequence === root.expectedOpen) root.expectedOpen = 0
                if (result.action === "save" && root.currentId) root.dirty = true
            } else if (result.items && result.sequence === root.expectedList) {
                root.items = result.items
                if (!root.currentId && !root.expectedOpen && !search.text && root.items.length)
                    root.openNote(root.items[0].id)
            } else if (result.created || result.note) {
                if (result.sequence !== root.expectedOpen) return
                root.expectedOpen = 0
                root.save()
                root.load(result.created || result.note)
                if (result.created) {
                    search.clear()
                    title.forceActiveFocus()
                    root.refresh()
                }
            } else if (result.saved || result.deleted) {
                if (result.saved === root.currentId) {
                    root.currentPinned = result.pinned
                    root.currentModified = result.modified
                    if (!root.dirty) root.statusText = "Saved"
                }
                root.refresh()
            }
        }
    }
    Timer { id: autosave; interval: 320; onTriggered: root.save() }
    Timer { id: searchDelay; interval: 170; onTriggered: root.refresh() }
    Shortcut { sequence: "Ctrl+S"; enabled: root.opened && !!root.currentId; onActivated: root.save() }

    function escapeHtml(value) {
        return value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
    }
    function inlineStyle(kind) {
        editor.forceActiveFocus()
        const selection = editor.cursorSelection
        if (!selection) return
        if (kind === "bold") selection.font.bold = !selection.font.bold
        else if (kind === "italic") selection.font.italic = !selection.font.italic
        else if (kind === "underline") selection.font.underline = !selection.font.underline
        else selection.font.strikeout = !selection.font.strikeout
        changed()
    }
    function paragraph(kind) {
        editor.forceActiveFocus()
        const plain = editor.getText(0, editor.length).replace(/[\u2028\u2029]/g, "\n")
        const start = editor.selectionStart > 0 ? plain.lastIndexOf("\n", editor.selectionStart - 1) + 1 : 0
        const selectionEnd = editor.selectionEnd > editor.selectionStart && plain[editor.selectionEnd - 1] === "\n"
            ? editor.selectionEnd - 1 : editor.selectionEnd
        const next = plain.indexOf("\n", selectionEnd)
        const end = next === -1 ? editor.length : next
        let offset = start
        const lines = plain.slice(start, end).split("\n").map(line => {
            const rich = editor.getFormattedText(offset, offset + line.length)
            offset += line.length + 1
            const fragment = /<!--StartFragment-->([\s\S]*?)<!--EndFragment-->/.exec(rich)?.[1]
            return fragment?.replace(/^\s*<(p|li|h[1-6]|pre)\b[^>]*>/i, "")
                .replace(/<\/(p|li|h[1-6]|pre)>\s*$/i, "") || escapeHtml(line) || "<br>"
        })
        let markup
        switch (kind) {
        case "bullets": case "numbers": case "tasks": {
            const tag = kind === "numbers" ? "ol" : "ul"
            const item = kind === "tasks" ? '<li class="unchecked">' : "<li>"
            markup = "<" + tag + ">" + lines.map(line => item + line + "</li>").join("") + "</" + tag + ">"
            break
        }
        case "quote":
            markup = lines.map(line => '<blockquote><p style="margin-left:18px;font-style:italic">'
                + line + "</p></blockquote>").join("")
            break
        case "code":
            markup = '<pre><span style="font-family:monospace; background-color:' + Theme.raised + '">'
                + escapeHtml(plain.slice(start, end)) + "</span></pre>"
            break
        default:
            markup = lines.map(line => "<" + kind + ">" + line + "</" + kind + ">").join("")
        }
        if (next !== -1) markup += '<p style="-qt-paragraph-type:empty"><br /></p>'
        const boundary = next !== -1 && plain[next + 1] !== "\n" ? end : -1
        editor.replaceRich(start, next === -1 ? end : end + 1, markup, boundary)
        editor.select(start, Math.min(end, editor.length))
    }
    function applyLink() {
        const url = linkField.text.trim()
        if (!/^(https?:\/\/\S+|mailto:\S+)$/i.test(url)) return
        const start = editor.selectionStart
        const end = editor.selectionEnd
        const label = editor.selectedText || url
        editor.replaceRich(start, end, '<a style="color:' + Theme.primary + '" href="' + escapeHtml(url)
            + '">' + escapeHtml(label) + "</a>", -1)
        editor.cursorPosition = Math.min(start + label.length, editor.length)
        choosingLink = false
        editor.forceActiveFocus()
    }

    Rectangle { anchors.fill: parent; radius: 24; color: Theme.surface }

    Surface {
        id: sidebar
        x: 13; y: 13; width: root.narrow ? Math.min(175, parent.width * .36) : 235
        height: parent.height - 26; radius: 17; color: Theme.low
        Label {
            x: 13; y: 10; height: 35; width: parent.width - 57
            text: "Notes"; font.pixelSize: 21; font.weight: Font.DemiBold
        }
        ToolButton {
            x: parent.width - width - 9; y: 12
            glyph: "note_add"; text: "New note"
            onClicked: root.createNote()
        }
        Field {
            id: search
            x: 9; y: 55; width: parent.width - 18; height: 34
            placeholderText: "Search notes"
            onTextChanged: searchDelay.restart()
        }
        ListView {
            x: 7; y: 99; width: parent.width - 14; height: parent.height - y - 6
            model: root.items
            spacing: 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Basic.ScrollIndicator.vertical: Basic.ScrollIndicator {}
            delegate: Basic.Button {
                id: entry
                required property var modelData
                readonly property bool selected: root.currentId === modelData.id
                width: ListView.view.width; height: 55
                text: modelData.title || "Untitled note"
                onClicked: root.openNote(modelData.id)
                Accessible.name: text
                background: Surface {
                    width: entry.width; height: entry.height; radius: 11
                    color: entry.selected || entry.down ? Theme.selection : entry.hovered ? Theme.hover : Theme.low
                    border.width: entry.activeFocus ? 1 : 0; border.color: Theme.primary
                }
                contentItem: Item {
                    Label {
                        width: parent.width - (pin.visible ? 21 : 0); height: 19
                        text: entry.text; font.weight: Font.DemiBold
                        color: entry.selected ? Theme.primary : Theme.ink
                    }
                    Label {
                        y: 23; width: parent.width; height: 17
                        text: Qt.formatDateTime(new Date(entry.modelData.modified), "dd MMM · HH:mm")
                        color: Theme.muted; font.pixelSize: 10
                    }
                    Icon {
                        id: pin; visible: entry.modelData.pinned
                        anchors.right: parent.right; y: 2
                        name: "keep"; size: 12; tint: Theme.primary
                    }
                }
            }
            Label {
                anchors.centerIn: parent
                visible: !parent.count
                text: search.text ? "No matching notes" : "No notes yet"
                color: Theme.muted; font.pixelSize: 11
            }
        }
    }

    Item {
        x: sidebar.x + sidebar.width + 14; y: 13
        width: parent.width - x - 14; height: parent.height - 26

        Column {
            anchors.centerIn: parent; width: parent.width
            spacing: 10; visible: !root.currentId
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "description"; materialFamily: notesIcons.name; size: 32; tint: Theme.primary
            }
            Label {
                width: parent.width; height: 32
                horizontalAlignment: Text.AlignHCenter
                text: root.statusText || "Select a note or create one"
                font.pixelSize: 13; color: Theme.muted
            }
        }
        Column {
            id: workspace
            width: parent.width; height: parent.height
            visible: !!root.currentId
            spacing: 8

            Row {
                id: editorHeader
                width: parent.width; height: 39; spacing: 4
                Field {
                    id: title
                    width: Math.max(0, editorHeader.width - 112); height: parent.height
                    placeholderText: "Untitled note"
                    font.pixelSize: 19; font.weight: Font.DemiBold
                    onTextEdited: root.changed()
                }
                ToolButton {
                    glyph: "keep"; text: root.currentPinned ? "Unpin" : "Pin"
                    selected: root.currentPinned
                    onClicked: NotesStore.request("pin", {id: root.currentId, pinned: !root.currentPinned})
                }
                ToolButton { glyph: "save"; text: "Save"; onClicked: root.save() }
                ToolButton { glyph: "delete"; text: "Delete"; onClicked: root.removeNote() }
            }
            Row {
                id: confirmRow
                visible: root.confirming; width: parent.width; height: 31; spacing: 5
                Label { width: parent.width - 145; height: parent.height; text: "Delete this note?" }
                CommandButton { text: "Cancel"; onClicked: root.confirming = false }
                CommandButton { text: "Delete"; onClicked: root.removeNote() }
            }
            Flow {
                id: toolbar
                width: parent.width; spacing: 4
                Repeater {
                    model: [
                        {icon:"format_bold", name:"Bold", kind:"bold"},
                        {icon:"format_italic", name:"Italic", kind:"italic"},
                        {icon:"format_underlined", name:"Underline", kind:"underline"},
                        {icon:"strikethrough_s", name:"Strikethrough", kind:"strike"},
                        {icon:"format_h1", name:"Heading 1", kind:"h1"},
                        {icon:"format_h2", name:"Heading 2", kind:"h2"},
                        {icon:"format_h3", name:"Heading 3", kind:"h3"},
                        {icon:"format_list_bulleted", name:"Bulleted list", kind:"bullets"},
                        {icon:"format_list_numbered", name:"Numbered list", kind:"numbers"},
                        {icon:"check_box", name:"Checklist", kind:"tasks"},
                        {icon:"format_quote", name:"Quote", kind:"quote"},
                        {icon:"code", name:"Code block", kind:"code"},
                        {icon:"link", name:"Link", kind:"link"}
                    ]
                    ToolButton {
                        required property var modelData
                        glyph: modelData.icon; text: modelData.name
                        onClicked: {
                            if (modelData.kind === "link") {
                                root.choosingLink = !root.choosingLink
                                if (root.choosingLink) linkField.forceActiveFocus()
                            } else if (index < 4) root.inlineStyle(modelData.kind)
                            else root.paragraph(modelData.kind)
                        }
                        required property int index
                    }
                }
            }
            Row {
                id: linkRow
                spacing: 5; width: parent.width; height: 32
                visible: root.choosingLink
                Field {
                    id: linkField
                    width: parent.width - apply.width - 5; height: parent.height
                    placeholderText: "https://"
                    onAccepted: root.applyLink()
                }
                CommandButton { id: apply; text: "Insert link"; onClicked: root.applyLink() }
            }
            Basic.ScrollView {
                id: writing
                width: parent.width
                height: Math.max(44, workspace.height - editorHeader.height - toolbar.height
                    - (confirmRow.visible ? confirmRow.height + workspace.spacing : 0)
                    - (linkRow.visible ? linkRow.height + workspace.spacing : 0) - 47)
                clip: true
                contentWidth: availableWidth
                background: Surface { width: writing.width; height: writing.height; radius: 15; color: Theme.low }
                Basic.TextArea {
                    id: editor
                    padding: 15
                    font.family: Theme.family
                    font.pixelSize: 14
                    textFormat: TextEdit.RichText
                    color: Theme.ink
                    placeholderText: "Write a note…"
                    placeholderTextColor: Theme.muted
                    wrapMode: TextEdit.Wrap
                    persistentSelection: true
                    selectByMouse: true
                    selectionColor: root.selectionFill
                    selectedTextColor: Theme.ink
                    onTextChanged: root.changed()
                    TapHandler {
                        acceptedModifiers: Qt.ControlModifier
                        onTapped: point => {
                            const url = editor.linkAt(point.position.x, point.position.y)
                            if (/^(https?:\/\/\S+|mailto:\S+)$/i.test(url)) Qt.openUrlExternally(url)
                        }
                    }

                    property var transactions: []
                    function replaceRich(start, end, markup, boundary) {
                        const before = Qt.md5(text)
                        let steps = end > start ? 2 : 1
                        if (end > start) remove(start, end)
                        insert(start, markup)
                        if (boundary >= 0 && /^[\u2028\u2029\n]{2}$/.test(getText(boundary, boundary + 2))) {
                            remove(boundary + 1, boundary + 2)
                            steps++
                        }
                        transactions = [{before, after: Qt.md5(text), steps}, ...transactions].slice(0, 15)
                    }
                    function history(redoing) {
                        const checksum = Qt.md5(text)
                        const entry = transactions.find(item => (redoing ? item.before : item.after) === checksum)
                        const target = redoing ? entry?.after : entry?.before
                        for (let step = 0; step < (entry?.steps ?? 1); step++) {
                            if (redoing) redo()
                            else undo()
                            if (target && Qt.md5(text) === target) break
                        }
                    }
                    Keys.onPressed: event => {
                        if (!(event.modifiers & Qt.ControlModifier)) return
                        if (event.key === Qt.Key_B) root.inlineStyle("bold")
                        else if (event.key === Qt.Key_I) root.inlineStyle("italic")
                        else if (event.key === Qt.Key_U) root.inlineStyle("underline")
                        else if (event.key === Qt.Key_Z) history(!!(event.modifiers & Qt.ShiftModifier))
                        else return
                        event.accepted = true
                    }
                }
            }
            Label {
                width: parent.width; height: 20
                text: root.statusText + (root.currentModified ? "  ·  " + Qt.formatDateTime(new Date(root.currentModified), "dd MMM yyyy, HH:mm") : "")
                font.pixelSize: 10; color: Theme.muted
            }
        }
    }

    component ToolButton: Basic.Button {
        id: tool
        required property string glyph
        property bool selected: false
        width: 32; height: 32
        Accessible.name: text
        Basic.ToolTip.visible: hovered
        Basic.ToolTip.text: text
        Basic.ToolTip.delay: 400
        contentItem: Icon {
            name: tool.glyph; materialFamily: root.notesGlyphs.includes(tool.glyph) ? notesIcons.name : Theme.iconFamily; size: 17
            tint: tool.selected || tool.activeFocus ? Theme.primary : Theme.ink
        }
        background: Surface {
            width: tool.width; height: tool.height; radius: 9
            color: tool.down || tool.selected ? Theme.selection : tool.hovered || tool.activeFocus ? Theme.hover : Theme.low
        }
    }
    component CommandButton: Basic.Button {
        id: button
        height: 31; implicitWidth: 68
        contentItem: Label { text: button.text; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11 }
        background: Surface {
            width: button.width; height: button.height; radius: 9
            color: button.down ? Theme.selection : button.hovered ? Theme.hover : Theme.low
        }
    }
    component Field: Basic.TextField {
        id: field
        font.family: Theme.family
        color: Theme.ink
        placeholderTextColor: Theme.muted
        selectionColor: root.selectionFill
        selectedTextColor: Theme.ink
        selectByMouse: true
        background: Surface {
            width: field.width; height: field.height; radius: 10
            color: Theme.low; border.width: field.activeFocus ? 1 : 0; border.color: Theme.primary
        }
    }
}
