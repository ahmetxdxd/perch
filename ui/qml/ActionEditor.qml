import QtQuick

// The form for one action. Works on a copy; `save` hands it back.
Column {
    id: e
    required property var theme
    property var action: ({})
    signal saved(var action)
    signal cancelled()
    readonly property int labelW: 110
    readonly property var icons: ["bolt", "cloud", "ask", "send", "note", "calendar", "terminal", "globe", "file", "folder", "link", "media"]
    spacing: 8

    // Assigning a new object makes everything below look again.
    function change(key, value) { action = Object.assign({}, action, { [key]: value }); }
    onActionChanged: if (action.id !== prompt.forId) prompt.load()

    component Line: Item {
        id: ln
        default property alias content: box.data
        property string label
        width: e.width
        height: Math.max(26, box.childrenRect.height)
        Text { y: 5; text: ln.label; color: e.theme.text; font.family: e.theme.font; font.pixelSize: 12 }
        Item { id: box; x: e.labelW; width: parent.width - x; height: childrenRect.height }
    }
    component Pick: Line {
        id: pk
        property string key
        property var options: []
        Chips {
            width: parent.width
            theme: e.theme
            options: pk.options
            current: e.action[pk.key] || ""
            onPicked: id => e.change(pk.key, id)
        }
    }
    component Input: Line {
        id: inp
        property string key
        property alias placeholder: inpField.placeholder
        Field {
            id: inpField
            width: parent.width
            theme: e.theme
            Component.onCompleted: text = e.action[inp.key] || ""
            onTextChanged: if (text !== (e.action[inp.key] || "")) e.change(inp.key, text)
        }
    }
    function options(ids, prefix) { return ids.map(id => ({ id: id, label: i18n.tr(prefix + id) })); }

    Line {
        label: i18n.tr("act.name")
        IconButton {
            theme: e.theme; icon: e.action.icon || "bolt"; size: 30; filled: true; tint: e.theme.accent
            // A click goes to the next picture.
            onClicked: e.change("icon", e.icons[(e.icons.indexOf(e.action.icon) + 1) % e.icons.length])
        }
        Field {
            x: 38
            width: parent.width - x
            theme: e.theme
            placeholder: i18n.tr("act.namePlaceholder")
            Component.onCompleted: text = e.action.name || ""
            onTextChanged: if (text !== (e.action.name || "")) e.change("name", text)
        }
    }
    Pick { label: i18n.tr("act.when"); key: "when"; options: e.options(["manual", "files", "text", "event", "daily", "done", "waiting"], "when.") }
    Input { visible: e.action.when === "daily"; label: i18n.tr("act.at"); key: "at"; placeholder: "09:00" }
    Line {
        visible: e.action.when === "event"
        label: i18n.tr("act.minutes")
        Slider {
            y: 8
            width: parent.width - 60
            theme: e.theme
            thick: true
            value: Math.min(1, (e.action.minutes || 0) / 120)
            onMoved: v => e.change("minutes", Math.round(v * 24) * 5)
        }
        Text { x: parent.width - 50; y: 5; text: (e.action.minutes || 0) + " min"; color: e.theme.dim; font.family: e.theme.font; font.pixelSize: 11 }
    }
    Pick { label: i18n.tr("act.kind"); key: "kind"; options: e.options(["agent", "upload", "message", "web", "command"], "kind.") }
    Pick { visible: e.action.kind === "agent"; label: i18n.tr("act.agent"); key: "agent"; options: actions.agents }
    Line {
        visible: e.action.kind === "upload" && actions.drives.length > 0
        label: i18n.tr("act.drive")
        Chips {
            width: parent.width
            theme: e.theme
            options: actions.drives.map(d => ({ id: d, label: d.slice(0, -1) }))
            current: (e.action.target || "").split(":")[0] + ":"
            onPicked: id => { e.change("target", id + (e.action.target || "").split(":").slice(1).join(":")); target.text = e.action.target; }
        }
    }
    Line {
        visible: e.action.kind !== "agent"
        label: i18n.tr("act.target." + (e.action.kind || "upload"))
        Field {
            id: target
            width: parent.width
            theme: e.theme
            placeholder: ({ upload: "drive:Folder", message: "telegram", web: "https://…", command: "notify-send \"$PERCH_TEXT\"" })[e.action.kind] || ""
            Component.onCompleted: text = e.action.target || ""
            onTextChanged: if (text !== (e.action.target || "")) e.change("target", text)
        }
    }
    Line {
        visible: ["agent", "message", "web"].indexOf(e.action.kind) >= 0
        label: i18n.tr(e.action.kind === "agent" ? "act.prompt" : "act.text")
        Rectangle {
            width: parent.width
            height: Math.max(76, prompt.implicitHeight + 16)
            radius: e.theme.round(9)
            color: e.theme.chip
            border.width: prompt.activeFocus ? 1 : 0
            border.color: e.theme.accent
            TextEdit {
                id: prompt
                property var forId
                function load() { forId = e.action.id; text = e.action.prompt || ""; }
                x: 11; y: 8
                width: parent.width - 22
                height: parent.height - 16
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                color: e.theme.text
                selectionColor: e.theme.accent
                selectedTextColor: e.theme.accentText
                font.family: e.theme.font
                font.pixelSize: 12
                selectByMouse: true
                Component.onCompleted: load()
                onTextChanged: if (text !== (e.action.prompt || "")) e.change("prompt", text)
                Keys.onEscapePressed: focus = false
            }
        }
    }
    // Names that are replaced; a click puts one into the text.
    Line {
        visible: ["agent", "message", "web"].indexOf(e.action.kind) >= 0
        label: ""
        Flow {
            width: parent.width
            spacing: 5
            Repeater {
                model: ["files", "text", "title", "start", "location", "link", "today", "date", "time", "song", "artist", "clipboard", "note", "agent", "project", "reply"]
                delegate: TextButton {
                    required property string modelData
                    theme: e.theme
                    implicitHeight: 20
                    tint: e.theme.dim
                    text: "{" + modelData + "}"
                    onClicked: prompt.insert(prompt.cursorPosition, text)
                }
            }
        }
    }
    Input { visible: e.action.kind === "agent" || e.action.kind === "command"; label: i18n.tr("act.dir"); key: "dir"; placeholder: i18n.tr("act.dirPlaceholder") }
    Toggle {
        visible: e.action.kind === "agent"
        width: e.width
        theme: e.theme
        label: i18n.tr("act.free")
        checked: e.action.free === true
        onToggled: v => e.change("free", v)
    }
    Text {
        width: e.width
        wrapMode: Text.WordWrap
        text: i18n.tr(e.action.kind === "agent" ? (e.action.free ? "act.hint.free" : "act.hint.agent") : "act.hint." + (e.action.kind || "upload"))
        color: e.action.kind === "agent" && e.action.free ? e.theme.warn : e.theme.dim
        font.family: e.theme.font
        font.pixelSize: 11
    }
    Row {
        spacing: 8
        TextButton { theme: e.theme; primary: true; tint: e.theme.accent; enabled: (e.action.name || "").trim() !== ""; text: i18n.tr("act.save"); onClicked: e.saved(e.action) }
        TextButton { theme: e.theme; text: i18n.tr("act.cancel"); onClicked: e.cancelled() }
    }
}
