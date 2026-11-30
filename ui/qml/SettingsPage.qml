import QtQuick

// Settings in five sections.
Column {
    id: s
    required property var theme
    property string section: "look"
    readonly property bool reordering: islandRow.dragging
    readonly property int labelW: 128
    readonly property int colW: (width - 28) / 2
    spacing: 10

    component Label: Text {
        width: s.labelW - 8
        color: s.theme.text
        font.family: s.theme.font
        font.pixelSize: 12
        elide: Text.ElideRight
    }
    component Heading: Text {
        color: s.theme.dim
        font.family: s.theme.font
        font.pixelSize: 11
        topPadding: 4
    }
    component Hint: Text {
        width: s.width
        wrapMode: Text.WordWrap
        color: s.theme.dim
        font.family: s.theme.font
        font.pixelSize: 11
    }
    component ChipRow: Item {
        id: cr
        property alias label: lbl.text
        property alias options: chipsItem.options
        property alias current: chipsItem.current
        signal picked(string id)
        width: s.width
        height: Math.max(26, chipsItem.height)
        Label { id: lbl; y: 5 }
        Chips {
            id: chipsItem
            theme: s.theme
            x: s.labelW
            y: 1
            width: parent.width - s.labelW
            onPicked: id => cr.picked(id)
        }
    }
    component Switch: Toggle {
        property string key
        width: s.colW
        theme: s.theme
        checked: settings[key] === true
        onToggled: v => settings.put(key, v)
    }
    component Switches: Grid {
        columns: 2
        columnSpacing: 28
    }
    function choices(ids, prefix) { return ids.map(id => ({ id: id, label: i18n.tr(prefix + id) })); }

    // ---- section tabs ----
    Chips {
        theme: s.theme
        width: s.width
        options: s.choices(["look", "island", "pages", "agents", "more"], "sec.")
        current: s.section
        onPicked: id => s.section = id
    }

    // ---- look ----
    Column {
        visible: s.section === "look"
        width: s.width
        spacing: 10
        ChipRow { label: i18n.tr("set.theme"); current: settings.theme; options: s.choices(["glass", "pixel", "minimal", "terminal"], "theme."); onPicked: id => settings.theme = id }
        ChipRow { label: i18n.tr("set.accent"); current: settings.accentMode; options: s.choices(["theme", "system", "custom"], "accent."); onPicked: id => settings.accentMode = id }
        Flow {
            visible: settings.accentMode === "custom"
            x: s.labelW
            width: s.width - s.labelW
            spacing: 8
            Repeater {
                model: ["#d97757", "#ff6b6b", "#ff9f43", "#ffd23f", "#33ff66", "#2ec4b6", "#4f8cff", "#a86bff", "#ff5fa2", "#f2f2f2"]
                delegate: Rectangle {
                    required property string modelData
                    width: 24; height: 24
                    radius: s.theme.round(12)
                    color: modelData
                    border.width: settings.accentColor.toLowerCase() === modelData ? 2 : 0
                    border.color: s.theme.text
                    TapHandler { onTapped: settings.accentColor = parent.modelData }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
            Field {
                theme: s.theme
                width: 92; height: 24
                text: settings.accentColor
                input.maximumLength: 7
                input.onEditingFinished: { settings.accentColor = text; text = settings.accentColor; }
                onAccepted: input.focus = false
            }
        }
        ChipRow { label: i18n.tr("set.avatar"); current: settings.avatarStyle; options: s.choices(["square", "round", "cat", "blob"], "avatar."); onPicked: id => settings.avatarStyle = id }
        ChipRow { label: i18n.tr("set.outfit"); current: settings.outfit; options: s.choices(["auto", "none", "beanie", "cap", "crown", "party", "bow", "headphones"], "outfit."); onPicked: id => settings.outfit = id }
        Heading { text: i18n.tr("set.avatarImages") }
        Repeater {
            model: agentScan.agents.filter(x => x.installed || bridge.agentIds.indexOf(x.id) >= 0 || settings.avatarImages[x.id] !== undefined)
            delegate: Item {
                id: lookRow
                required property var modelData
                width: s.width; height: 30
                AgentChar {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 3
                    theme: s.theme
                    agent: lookRow.modelData.id
                    agentState: ""
                }
                Text {
                    x: 38
                    anchors.verticalCenter: parent.verticalCenter
                    text: lookRow.modelData.name
                    color: s.theme.text
                    font.family: s.theme.font
                    font.pixelSize: 12
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Repeater {
                        model: ["", "#ff6b6b", "#ff9f43", "#ffd23f", "#4cd964", "#2ec4b6", "#4f8cff", "#a86bff", "#ff5fa2"]
                        delegate: Rectangle {
                            id: sw
                            required property string modelData
                            readonly property bool on: (settings.agentColors[lookRow.modelData.id] || "") === modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16; height: 16
                            radius: s.theme.round(8)
                            color: modelData === "" ? (s.theme.agentColors[lookRow.modelData.id] || "#9aa0a6") : modelData
                            border.width: on ? 2 : 0
                            border.color: s.theme.text
                            TapHandler { onTapped: settings.setEntry("agentColors", lookRow.modelData.id, sw.modelData) }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                        }
                    }
                    TextButton {
                        theme: s.theme; implicitHeight: 24
                        text: i18n.tr("set.pickImage")
                        onClicked: {
                            var p = windowHelper.pickImage(lookRow.modelData.name);
                            if (p !== "") settings.setEntry("avatarImages", lookRow.modelData.id, p);
                        }
                    }
                    IconButton {
                        visible: settings.avatarImages[lookRow.modelData.id] !== undefined
                        theme: s.theme; icon: "close"; size: 24; iconSize: 12; tint: s.theme.danger
                        onClicked: settings.setEntry("avatarImages", lookRow.modelData.id, "")
                    }
                }
            }
        }
    }

    // ---- island ----
    Column {
        visible: s.section === "island"
        width: s.width
        spacing: 10
        Switches {
            Switch { key: "floating"; label: i18n.tr("set.floating") }
            Switch { key: "autoHide"; label: i18n.tr("set.autoHide") }
            Switch { key: "hideOnFullscreen"; label: i18n.tr("set.hideFullscreen") }
            Switch { key: "systemInIsland"; label: i18n.tr("set.sysIsland") }
        }
        Heading { text: i18n.tr("set.peeks") }
        Switches {
            Switch { key: "peekAgents"; label: i18n.tr("set.peekAgents") }
            Switch { key: "peekMedia"; label: i18n.tr("set.peekMedia") }
            Switch { key: "peekVolume"; label: i18n.tr("set.peekVolume") }
        }
        ChipRow {
            visible: windowHelper.screens.length > 1
            label: i18n.tr("set.screen")
            current: windowHelper.screens.indexOf(settings.screen) >= 0 ? settings.screen : ""
            options: [{ id: "", label: i18n.tr("set.screenAuto") }].concat(windowHelper.screens.map(n => ({ id: n, label: n })))
            onPicked: id => settings.screen = id
        }
        Heading { text: i18n.tr("set.islandOrder") }
        ReorderRow {
            id: islandRow
            ids: settings.islandOrder
            spacing: 6
            onReordered: order => settings.islandOrder = order
            itemDelegate: Component {
                Rectangle {
                    property string tid: ""
                    property bool ghost: false
                    width: lab.implicitWidth + 20; height: 26
                    radius: s.theme.round(13)
                    color: ghost ? s.theme.accent : s.theme.chip
                    Text {
                        id: lab
                        anchors.centerIn: parent
                        text: i18n.tr("part." + parent.tid)
                        color: parent.ghost ? s.theme.accentText : s.theme.text
                        font.family: s.theme.font
                        font.pixelSize: 12
                    }
                }
            }
        }
        Hint { text: i18n.tr("set.dragHint") }
    }

    // ---- pages ----
    Column {
        visible: s.section === "pages"
        width: s.width
        spacing: 10
        ChipRow {
            label: i18n.tr("set.defaultTab")
            current: settings.defaultTab
            options: s.choices(["home", "agents", "ask", "media", "tools", "focus", "system"], "tab.")
            onPicked: id => settings.defaultTab = id
        }
        Heading { text: i18n.tr("set.widgets") }
        Switches {
            Switch { key: "showClock"; label: i18n.tr("set.clock") }
            Switch { key: "showWeather"; label: i18n.tr("set.weather") }
            Switch { key: "showAgents"; label: i18n.tr("set.agents") }
            Switch { key: "showAsk"; label: i18n.tr("set.askPage") }
            Switch { key: "showMedia"; label: i18n.tr("set.media") }
            Switch { key: "showTools"; label: i18n.tr("set.tools") }
            Switch { key: "showFocus"; label: i18n.tr("set.focusPage") }
            Switch { key: "showSystem"; label: i18n.tr("set.system") }
            Switch { key: "showBattery"; label: i18n.tr("set.battery") }
            Switch { key: "showRadios"; label: i18n.tr("set.radios") }
        }
        Heading { text: i18n.tr("set.measure") }
        Switches {
            Switch { key: "sysCpu"; label: i18n.tr("sys.cpu") }
            Switch { key: "sysRam"; label: i18n.tr("sys.ram") }
            Switch { key: "sysDisk"; label: i18n.tr("sys.disk") }
            Switch { key: "sysNet"; label: i18n.tr("sys.net") }
            Switch { key: "sysTemp"; label: i18n.tr("sys.temp") }
        }
    }

    // ---- agents ----
    Column {
        visible: s.section === "agents"
        width: s.width
        spacing: 10
        Switches {
            Switch { key: "answerHere"; label: i18n.tr("set.answerHere") }
            Switch { key: "notifyWaiting"; label: i18n.tr("set.notifyWaiting") }
            Switch { key: "notifyDone"; label: i18n.tr("set.notifyDone") }
            Switch { key: "sound"; label: i18n.tr("set.sound") }
        }
        Heading { text: i18n.tr("set.hooks") }
        Repeater {
            model: agentScan.agents.filter(x => x.hooks && x.installed)
            delegate: Item {
                id: conn
                required property var modelData
                width: s.width; height: 32
                AgentChar { x: 3; anchors.verticalCenter: parent.verticalCenter; theme: s.theme; agent: conn.modelData.id; agentState: "" }
                Text {
                    x: 38
                    anchors.verticalCenter: parent.verticalCenter
                    text: conn.modelData.name
                    color: s.theme.text; font.family: s.theme.font; font.pixelSize: 12
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Text {
                        visible: conn.modelData.connected
                        anchors.verticalCenter: parent.verticalCenter
                        text: i18n.tr("agents.connected")
                        color: s.theme.ok; font.family: s.theme.font; font.pixelSize: 12
                    }
                    TextButton {
                        theme: s.theme
                        primary: !conn.modelData.connected
                        tint: primary ? s.theme.accent : s.theme.text
                        text: i18n.tr(conn.modelData.connected ? "agents.disconnect" : "agents.connect")
                        onClicked: agentScan.setHooks(conn.modelData.id, !conn.modelData.connected)
                    }
                }
            }
        }
        Hint { text: agentScan.message !== "" ? agentScan.message : i18n.tr("set.hooksHint") }
    }

    // ---- more ----
    Column {
        visible: s.section === "more"
        width: s.width
        spacing: 10
        Switches {
            Switch { key: "use24h"; label: i18n.tr("set.h24") }
            Switch { key: "showSeconds"; label: i18n.tr("set.seconds") }
            Switch { key: "fahrenheit"; label: i18n.tr("set.fahrenheit") }
            Switch { key: "lyrics"; label: i18n.tr("set.lyrics") }
            Switch { key: "clipboardHistory"; label: i18n.tr("set.clipboard") }
            Switch { key: "focusGuard"; label: i18n.tr("set.focusGuard") }
        }
        Item {
            width: s.width; height: 30
            Label { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.city") }
            Field {
                id: city
                theme: s.theme
                x: s.labelW
                width: parent.width - x
                text: settings.city
                placeholder: i18n.tr("set.cityPlaceholder")
                input.onEditingFinished: settings.city = text
                onAccepted: input.focus = false
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !city.input.activeFocus && settings.city !== ""
                    font.family: s.theme.font
                    font.pixelSize: 11
                    text: weather.status === "notfound" ? i18n.tr("set.cityNotFound")
                        : weather.status === "offline" ? i18n.tr("set.offline")
                        : weather.status === "loading" ? "…"
                        : weather.ok ? "✓ " + weather.place : ""
                    color: weather.status === "notfound" ? s.theme.danger : s.theme.dim
                }
            }
        }
        Heading { text: i18n.tr("set.links") }
        Flow {
            visible: settings.links.length > 0
            width: s.width
            spacing: 6
            Repeater {
                model: settings.links
                delegate: TextButton {
                    required property string modelData
                    required property int index
                    theme: s.theme
                    icon: "close"
                    text: modelData.split("|")[0]
                    onClicked: settings.links = settings.links.filter((x, i) => i !== index)
                }
            }
        }
        Row {
            width: s.width
            spacing: 8
            function addLink() {
                var name = linkName.text.trim().replace(/\|/g, " "), url = linkUrl.text.trim();
                if (name === "" || url === "") return;
                if (!/^[a-z][a-z0-9+.-]*:/i.test(url)) url = "https://" + url;
                settings.links = Array.from(settings.links).concat([name + "|" + url]);
                linkName.text = "";
                linkUrl.text = "";
            }
            id: linkRow
            Field { id: linkName; theme: s.theme; width: 130; placeholder: i18n.tr("set.linkName"); onAccepted: linkUrl.input.forceActiveFocus() }
            Field { id: linkUrl; theme: s.theme; width: parent.width - 130 - 46; placeholder: i18n.tr("set.linkUrl"); onAccepted: linkRow.addLink() }
            IconButton { theme: s.theme; icon: "plus"; size: 30; filled: true; onClicked: linkRow.addLink() }
        }
        Hint { text: i18n.tr("set.about").replace("%1", appVersion) }
    }
}
