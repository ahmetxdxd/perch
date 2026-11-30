import QtQuick

// All settings, in sections. Used in the island, and with a list of sections at the side in
// the settings window.
Column {
    id: s
    required property var theme
    property string section: "look"
    property bool windowed: false
    signal windowWanted()
    // A file dialog must not close the island behind it.
    property bool busy: false
    function pick(f) {
        busy = true;
        var p = f();
        busy = false;
        return p;
    }
    readonly property var sections: ["look", "character", "island", "home", "pages", "clock", "calendar", "music", "actions", "agents", "more"]
    readonly property bool reordering: islandRow.dragging
    readonly property int labelW: 138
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
    // A number with its slider. `none` is the text for -1, where the theme decides.
    component NumberRow: Item {
        id: nr
        property string key
        property alias label: nrLabel.text
        property int from: 0
        property int to: 100
        property int step: 1
        property string unit: ""
        property string none: ""
        readonly property int value: settings[key]
        width: s.width
        height: 26
        Label { id: nrLabel; y: 5 }
        Slider {
            x: s.labelW
            width: parent.width - x - 96
            anchors.verticalCenter: parent.verticalCenter
            theme: s.theme
            thick: true
            value: nr.value < nr.from ? 0 : (nr.value - nr.from) / (nr.to - nr.from)
            onMoved: v => settings.put(nr.key, Math.round((nr.from + v * (nr.to - nr.from)) / nr.step) * nr.step)
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: nr.none !== "" ? 30 : 0
            anchors.verticalCenter: parent.verticalCenter
            text: nr.value < nr.from ? nr.none : nr.value + nr.unit
            color: s.theme.dim
            font.family: s.theme.font
            font.pixelSize: 11
            font.features: { "tnum": 1 }
        }
        IconButton {
            visible: nr.none !== "" && nr.value >= nr.from
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            theme: s.theme; icon: "close"; size: 24; iconSize: 11; tint: s.theme.dim
            onClicked: settings.put(nr.key, -1)
        }
    }
    component ColorSetting: Item {
        id: cs
        property string key
        property alias label: csLabel.text
        property alias allowNone: csColors.allowNone
        width: s.width
        height: Math.max(26, csColors.height)
        Label { id: csLabel; y: 5 }
        ColorRow {
            id: csColors
            x: s.labelW
            y: 1
            width: parent.width - x
            theme: s.theme
            current: settings[cs.key]
            onPicked: c => settings.put(cs.key, c)
        }
    }
    component SoundRow: ChipRow {
        id: sr
        property string key
        readonly property bool own: settings[key].startsWith("/")
        current: own ? "own" : settings[key]
        options: s.choices(["message-attention", "message-new-instant", "complete", "bell", "dialog-information", "dialog-warning"], "snd.")
            .concat([{ id: "own", label: own ? settings[key].split("/").pop() : i18n.tr("set.ownSound") }])
        onPicked: id => {
            var v = id === "own" ? s.pick(() => windowHelper.pickSound(sr.label)) : id;
            if (v !== "") settings.put(key, v);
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
    Item {
        visible: !s.windowed
        width: s.width
        height: secChips.height
        Chips {
            id: secChips
            theme: s.theme
            width: parent.width - 36
            options: s.choices(s.sections, "sec.")
            current: s.section
            onPicked: id => s.section = id
        }
        IconButton { anchors.right: parent.right; theme: s.theme; icon: "size"; tint: s.theme.accent; onClicked: s.windowWanted() }
    }

    // ---- look ----
    Column {
        visible: s.section === "look"
        width: s.width
        spacing: 10
        ChipRow { label: i18n.tr("set.theme"); current: settings.theme; options: s.choices(["glass", "pixel", "minimal", "terminal", "midnight", "frost", "candy", "paper", "desktop"], "theme."); onPicked: id => settings.theme = id }
        ChipRow { label: i18n.tr("set.accent"); current: settings.accentMode; options: s.choices(["theme", "system", "cover", "custom"], "accent."); onPicked: id => settings.accentMode = id }
        ColorSetting { visible: settings.accentMode === "custom"; key: "accentColor"; allowNone: false; label: "" }
        ColorSetting { key: "backColor"; label: i18n.tr("set.back") }
        ColorSetting { key: "textColor"; label: i18n.tr("set.text") }
        ColorSetting { key: "borderColor"; label: i18n.tr("set.border") }
        NumberRow { key: "borderWidth"; label: i18n.tr("set.borderWidth"); from: 0; to: 6; unit: " px"; none: i18n.tr("set.asTheme") }
        NumberRow { key: "radius"; label: i18n.tr("set.radius"); from: 0; to: 48; unit: " px"; none: i18n.tr("set.asTheme") }
        NumberRow { key: "opacity"; label: i18n.tr("set.opacity"); from: 0; to: 100; unit: " %"; none: i18n.tr("set.asTheme") }
        NumberRow { key: "uiScale"; label: i18n.tr("set.scale"); from: 70; to: 160; step: 5; unit: " %" }
        Switches {
            Switch { key: "blur"; label: i18n.tr("set.blur") }
        }
        ChipRow { label: i18n.tr("set.fill"); current: settings.fill; options: s.choices(["plain", "gradient", "image", "cover"], "fill."); onPicked: id => settings.fill = id }
        ColorSetting { visible: settings.fill === "gradient"; key: "gradientColor"; allowNone: false; label: i18n.tr("set.gradient") }
        Switches {
            visible: settings.fill === "gradient"
            Switch { key: "gradientAcross"; label: i18n.tr("set.gradientAcross") }
        }
        Item {
            visible: settings.fill === "image"
            width: s.width; height: 28
            Label { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.image") }
            TextButton {
                id: pickFill
                x: s.labelW
                theme: s.theme
                text: i18n.tr("set.pick")
                onClicked: {
                    var p = s.pick(() => windowHelper.pickImage(i18n.tr("set.image")));
                    if (p !== "") settings.fillImage = p;
                }
            }
            Hint { x: pickFill.x + pickFill.width + 10; width: parent.width - x; wrapMode: Text.NoWrap; elide: Text.ElideMiddle; anchors.verticalCenter: parent.verticalCenter; text: settings.fillImage }
        }
        NumberRow { visible: settings.fill === "image" || settings.fill === "cover"; key: "fillDim"; label: i18n.tr("set.fillDim"); from: 0; to: 95; unit: " %" }
        ChipRow { label: i18n.tr("set.effect"); current: settings.effect; options: s.choices(["none", "live", "stars", "snow", "rain", "bubbles", "embers", "aurora"], "effect."); onPicked: id => settings.effect = id }
        NumberRow { visible: settings.effect !== "none" && settings.effect !== "aurora"; key: "effectAmount"; label: i18n.tr("set.effectAmount"); from: 4; to: 60 }
        ChipRow { label: i18n.tr("set.motion"); current: settings.motion; options: s.choices(["off", "calm", "normal", "fast", "bouncy"], "motion."); onPicked: id => settings.motion = id }
        Item {
            width: s.width; height: 30
            Label { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.font") }
            Field { id: fontSearch; theme: s.theme; x: s.labelW; width: parent.width - x - (fontReset.visible ? fontReset.width + 8 : 0); placeholder: settings.fontFamily || i18n.tr("set.fontSearch") }
            TextButton { id: fontReset; visible: settings.fontFamily !== ""; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; theme: s.theme; text: i18n.tr("set.fontDefault"); onClicked: settings.fontFamily = "" }
        }
        Flow {
            visible: fontSearch.text.trim() !== ""
            x: s.labelW
            width: s.width - x
            spacing: 6
            Repeater {
                model: fontSearch.text.trim() === "" ? [] : windowHelper.fonts().filter(f => f.toLowerCase().indexOf(fontSearch.text.trim().toLowerCase()) >= 0).slice(0, 14)
                TextButton {
                    required property string modelData
                    theme: s.theme
                    text: modelData
                    onClicked: { settings.fontFamily = modelData; fontSearch.text = ""; }
                }
            }
        }
        Heading { text: i18n.tr("set.looks") }
        Flow {
            width: s.width
            spacing: 6
            Repeater {
                model: Object.keys(settings.looks)
                Row {
                    id: lookItem
                    required property string modelData
                    spacing: 0
                    TextButton { theme: s.theme; text: lookItem.modelData; onClicked: settings.applyLook(lookItem.modelData) }
                    IconButton { theme: s.theme; icon: "close"; size: 28; iconSize: 11; tint: s.theme.dim; onClicked: settings.setEntry("looks", lookItem.modelData, "") }
                }
            }
        }
        Row {
            spacing: 8
            Field { id: lookName; theme: s.theme; width: 190; placeholder: i18n.tr("set.lookName"); onAccepted: saveLook.clicked() }
            TextButton {
                id: saveLook
                theme: s.theme; implicitHeight: 30
                text: i18n.tr("set.saveLook")
                enabled: lookName.text.trim() !== ""
                onClicked: { settings.saveLook(lookName.text); lookName.text = ""; }
            }
            TextButton { theme: s.theme; implicitHeight: 30; tint: s.theme.dim; text: i18n.tr("set.resetLook"); onClicked: settings.reset(true) }
        }
    }

    // ---- character ----
    Column {
        visible: s.section === "character"
        width: s.width
        spacing: 10
        Rectangle {
            width: s.width; height: 92
            radius: s.theme.round(12)
            color: s.theme.chip
            AgentChar { id: demo; anchors.centerIn: parent; anchors.verticalCenterOffset: 6; scale: 2.6; theme: s.theme; agent: ""; agentState: "idle" }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: demo.wake() }
        }
        ChipRow { label: i18n.tr("set.avatar"); current: settings.avatarStyle; options: s.choices(["square", "round", "cat", "blob", "ghost", "bunny", "bear", "robot"], "avatar."); onPicked: id => settings.avatarStyle = id }
        ChipRow { label: i18n.tr("set.outfit"); current: settings.outfit; options: s.choices(["auto", "none", "beanie", "cap", "crown", "party", "bow", "headphones", "glasses", "halo", "flower", "santa", "witch"], "outfit."); onPicked: id => settings.outfit = id }
        ColorSetting { key: "eyeColor"; allowNone: false; label: i18n.tr("set.eyes") }
        Switches {
            Switch { key: "blink"; label: i18n.tr("set.blink") }
            Switch { key: "followCursor"; label: i18n.tr("set.follow") }
            Switch { key: "dance"; label: i18n.tr("set.dance") }
        }
        NumberRow { key: "sleepMinutes"; label: i18n.tr("set.sleep"); from: 0; to: 60; unit: " min" }
        Heading { text: i18n.tr("set.avatarImages") }
        Repeater {
            model: [{ id: "", name: i18n.tr("set.mascot") }].concat(agentScan.agents.filter(x => x.installed || bridge.agentIds.indexOf(x.id) >= 0 || settings.avatarImages[x.id] !== undefined))
            delegate: Item {
                id: lookRow
                required property var modelData
                readonly property string key: modelData.id || "mascot"
                width: s.width; height: 30
                AgentChar {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 3
                    theme: s.theme
                    agent: lookRow.modelData.id
                    agentState: lookRow.modelData.id === "" ? "idle" : ""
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
                            readonly property bool on: (settings.agentColors[lookRow.key] || "") === modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16; height: 16
                            radius: s.theme.round(8)
                            color: modelData === "" ? (s.theme.agentColors[lookRow.modelData.id] || "#9aa0a6") : modelData
                            border.width: on ? 2 : 0
                            border.color: s.theme.text
                            TapHandler { onTapped: settings.setEntry("agentColors", lookRow.key, sw.modelData) }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                        }
                    }
                    TextButton {
                        theme: s.theme; implicitHeight: 24
                        text: i18n.tr("set.pickImage")
                        onClicked: {
                            var p = s.pick(() => windowHelper.pickImage(lookRow.modelData.name));
                            if (p !== "") settings.setEntry("avatarImages", lookRow.key, p);
                        }
                    }
                    IconButton {
                        visible: settings.avatarImages[lookRow.key] !== undefined
                        theme: s.theme; icon: "close"; size: 24; iconSize: 12; tint: s.theme.danger
                        onClicked: settings.setEntry("avatarImages", lookRow.key, "")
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
        NumberRow { visible: settings.floating; key: "edgeGap"; label: i18n.tr("set.gap"); from: 0; to: 60; unit: " px" }
        ChipRow { label: i18n.tr("set.position"); current: settings.position; options: s.choices(["left", "center", "right"], "pos."); onPicked: id => settings.position = id }
        ChipRow { label: i18n.tr("set.openOn"); current: settings.openOn; options: s.choices(["hover", "click"], "on."); onPicked: id => settings.openOn = id }
        NumberRow { visible: settings.openOn === "hover"; key: "hoverDelay"; label: i18n.tr("set.hoverDelay"); from: 0; to: 1000; step: 10; unit: " ms" }
        NumberRow { key: "closeDelay"; label: i18n.tr("set.closeDelay"); from: 100; to: 3000; step: 50; unit: " ms" }
        NumberRow { key: "islandHeight"; label: i18n.tr("set.islandHeight"); from: 28; to: 56; unit: " px" }
        NumberRow { key: "islandSpacing"; label: i18n.tr("set.islandSpacing"); from: 4; to: 32; unit: " px" }
        NumberRow { key: "openWidth"; label: i18n.tr("set.openWidth"); from: 520; to: 760; step: 10; unit: " px" }
        NumberRow { key: "maxHeight"; label: i18n.tr("set.maxHeight"); from: 300; to: 560; step: 10; unit: " px" }
        Heading { text: i18n.tr("set.peeks") }
        Switches {
            Switch { key: "peekAgents"; label: i18n.tr("set.peekAgents") }
            Switch { key: "peekMedia"; label: i18n.tr("set.peekMedia") }
            Switch { key: "peekVolume"; label: i18n.tr("set.peekVolume") }
            Switch { key: "peekEvents"; label: i18n.tr("set.peekEvents") }
        }
        NumberRow { key: "peekSeconds"; label: i18n.tr("set.peekSeconds"); from: 2; to: 30; unit: " s" }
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
                    readonly property bool off: settings.islandHidden.indexOf(tid) >= 0
                    opacity: off && !ghost ? 0.45 : 1
                    TapHandler {
                        enabled: !parent.ghost
                        onTapped: {
                            var id = parent.tid;
                            settings.islandHidden = parent.off ? settings.islandHidden.filter(x => x !== id) : Array.from(settings.islandHidden).concat([id]);
                        }
                    }
                    width: lab.implicitWidth + 14; height: 26
                    radius: s.theme.round(13)
                    color: ghost ? s.theme.accent : s.theme.chip
                    Text {
                        id: lab
                        anchors.centerIn: parent
                        text: i18n.tr("part." + parent.tid)
                        color: parent.ghost ? s.theme.accentText : s.theme.text
                        font.family: s.theme.font
                        font.pixelSize: 11
                        font.strikeout: parent.off
                    }
                }
            }
        }
        Hint { text: i18n.tr("set.dragHint") }
    }

    // ---- home ----
    Column {
        visible: s.section === "home"
        width: s.width
        spacing: 10
        Hint { text: i18n.tr("set.homeHint") }
        Heading { text: i18n.tr("set.homeWidgets") }
        Flow {
            width: s.width
            spacing: 6
            Repeater {
                model: Object.keys(homeInfo.sizesOf)
                TextButton {
                    required property string modelData
                    readonly property bool on: homeInfo.items.some(x => x.id === modelData)
                    theme: s.theme
                    primary: on
                    tint: on ? s.theme.accent : s.theme.text
                    text: i18n.tr("widget." + modelData)
                    onClicked: on ? homeInfo.removeWidget(modelData) : homeInfo.addWidget(modelData)
                }
            }
        }
        Heading { text: i18n.tr("set.homePresets") }
        Flow {
            width: s.width
            spacing: 6
            Repeater {
                model: Object.keys(homeInfo.presets)
                TextButton {
                    required property string modelData
                    theme: s.theme
                    text: i18n.tr("preset." + modelData)
                    onClicked: settings.homeWidgets = homeInfo.presets[modelData]
                }
            }
        }
        // Knows the widgets; shown here as a preview.
        HomePage {
            id: homeInfo
            theme: s.theme
            now: new Date()
            enabled: false
            width: s.width
            opacity: 0.9
        }
    }

    // ---- pages ----
    Column {
        visible: s.section === "pages"
        width: s.width
        spacing: 10
        ChipRow {
            label: i18n.tr("set.defaultTab")
            current: settings.defaultTab
            options: s.choices(["home", "agents", "ask", "media", "calendar", "tools", "focus", "system"], "tab.")
            onPicked: id => settings.defaultTab = id
        }
        Heading { text: i18n.tr("set.widgets") }
        Switches {
            Switch { key: "showClock"; label: i18n.tr("set.clock") }
            Switch { key: "showWeather"; label: i18n.tr("set.weather") }
            Switch { key: "showAgents"; label: i18n.tr("set.agents") }
            Switch { key: "showAsk"; label: i18n.tr("set.askPage") }
            Switch { key: "showMedia"; label: i18n.tr("set.media") }
            Switch { key: "showCalendar"; label: i18n.tr("set.calendar") }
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

    // ---- actions ----
    onSectionChanged: if (section === "actions") actions.refresh()
    Column {
        id: act
        property var editing: null
        visible: s.section === "actions"
        width: s.width
        spacing: 8
        Hint { text: i18n.tr("act.intro") }
        Repeater {
            model: act.editing === null ? actions.list : []
            delegate: Rectangle {
                id: actRow
                required property var modelData
                width: s.width; height: 40
                radius: s.theme.round(10)
                color: actHover.hovered ? s.theme.chipHover : s.theme.chip
                HoverHandler { id: actHover }
                TapHandler { onTapped: act.editing = actRow.modelData }
                Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: actRow.modelData.icon; size: 17; color: s.theme.accent }
                Label { x: 40; anchors.verticalCenter: parent.verticalCenter; width: 200; text: actRow.modelData.name }
                Text { x: 248; anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("when." + actRow.modelData.when) + " → " + i18n.tr("kind." + actRow.modelData.kind); color: s.theme.dim; font.family: s.theme.font; font.pixelSize: 11 }
                Row {
                    visible: actHover.hovered
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    IconButton { theme: s.theme; icon: "chevron"; size: 26; iconSize: 14; rotation: 180; tint: s.theme.dim; onClicked: actions.move(actRow.modelData.id, -1) }
                    IconButton { theme: s.theme; icon: "chevron"; size: 26; iconSize: 14; tint: s.theme.dim; onClicked: actions.move(actRow.modelData.id, 1) }
                    IconButton { theme: s.theme; icon: "trash"; size: 26; iconSize: 14; tint: s.theme.danger; onClicked: actions.remove(actRow.modelData.id) }
                }
            }
        }
        TextButton {
            visible: act.editing === null
            theme: s.theme
            icon: "plus"
            text: i18n.tr("act.new")
            onClicked: act.editing = { icon: "bolt", when: "manual", kind: "agent", agent: actions.agents.length > 0 ? actions.agents[0].id : "", minutes: 15, at: "09:00" }
        }
        Loader {
            active: act.editing !== null
            visible: active
            width: s.width
            sourceComponent: ActionEditor {
                theme: s.theme
                Component.onCompleted: action = act.editing
                onSaved: a => { actions.save(a); act.editing = null; }
                onCancelled: act.editing = null
            }
        }
        Heading { visible: act.editing === null && actions.presets.length > 0; text: i18n.tr("act.presets") }
        Flow {
            visible: act.editing === null
            width: s.width
            spacing: 6
            Repeater {
                model: actions.presets
                TextButton {
                    required property var modelData
                    theme: s.theme
                    icon: modelData.icon
                    text: modelData.name
                    // Opens the form, so that nothing starts to act unseen.
                    onClicked: act.editing = modelData
                }
            }
        }
        Heading { visible: act.editing === null; text: i18n.tr("act.clouds") }
        Row {
            visible: act.editing === null && actions.hasRclone
            spacing: 8
            TextButton { theme: s.theme; icon: "plus"; text: "Google Drive"; onClicked: actions.connectDrive("drive") }
            TextButton { theme: s.theme; icon: "plus"; text: "Dropbox"; onClicked: actions.connectDrive("dropbox") }
        }
        Hint { visible: act.editing === null; text: !actions.hasRclone ? i18n.tr("act.noRclone") : actions.drives.length > 0 ? i18n.tr("act.drives").replace("%1", actions.drives.map(d => d.slice(0, -1)).join(", ")) : i18n.tr("act.noDrive") }
        ChipRow {
            visible: act.editing === null
            label: i18n.tr("act.drop")
            current: settings.dropAction
            options: [{ id: "", label: i18n.tr("act.keep") }].concat(actions.list.filter(a => a.when === "files").map(a => ({ id: a.id, label: a.name })))
            onPicked: id => settings.dropAction = id
        }
        Switches {
            visible: act.editing === null
            Switch { key: "peekActions"; label: i18n.tr("act.peek") }
            Switch { key: "notifyActions"; label: i18n.tr("act.notify") }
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
        SoundRow { visible: settings.sound; key: "soundWaiting"; label: i18n.tr("set.soundWaiting") }
        SoundRow { visible: settings.sound; key: "soundDone"; label: i18n.tr("set.soundDone") }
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

    // ---- clock and weather ----
    Column {
        visible: s.section === "clock"
        width: s.width
        spacing: 10
        ChipRow { label: i18n.tr("set.clockStyle"); current: settings.clockStyle; options: s.choices(["digital", "thin", "stacked", "analog", "words"], "clock."); onPicked: id => settings.clockStyle = id }
        ChipRow {
            label: i18n.tr("set.date")
            current: settings.dateFormat
            options: ["dddd, d MMMM", "ddd d MMM", "d MMMM yyyy", "dd.MM.yyyy", "MM/dd/yyyy", "yyyy-MM-dd"].map(f => ({ id: f, label: new Date().toLocaleDateString(Qt.locale("en_GB"), f) }))
            onPicked: id => settings.dateFormat = id
        }
        Switches {
            Switch { key: "use24h"; label: i18n.tr("set.h24") }
            Switch { key: "showSeconds"; label: i18n.tr("set.seconds") }
            Switch { key: "fahrenheit"; label: i18n.tr("set.fahrenheit") }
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
        Heading { text: i18n.tr("set.zones") }
        Flow {
            visible: settings.zones.length > 0
            width: s.width
            spacing: 6
            Repeater {
                model: settings.zones
                TextButton {
                    required property string modelData
                    theme: s.theme
                    icon: "close"
                    text: modelData.split("/").pop().replace(/_/g, " ")
                    onClicked: settings.zones = settings.zones.filter(x => x !== modelData)
                }
            }
        }
        Field {
            id: zone
            theme: s.theme
            width: s.width
            placeholder: i18n.tr("set.zonePlaceholder")
            sendIcon: true
            onAccepted: {
                var z = calendar.findZone(text);
                if (z === "") return;
                settings.zones = Array.from(settings.zones).concat([z]);
                text = "";
            }
        }
    }

    // ---- calendar ----
    Column {
        visible: s.section === "calendar"
        width: s.width
        spacing: 10
        Heading { text: i18n.tr("set.google") }
        Row {
            spacing: 8
            TextButton { theme: s.theme; visible: google.status === "none"; text: i18n.tr("google.client"); primary: true; tint: s.theme.accent; onClicked: { var p = s.pick(() => windowHelper.pickJson(i18n.tr("google.client"))); if (p !== "") google.loadClient(p); } }
            TextButton { theme: s.theme; visible: google.status === "none"; icon: "link"; text: i18n.tr("google.console"); onClicked: Qt.openUrlExternally("https://console.cloud.google.com/auth/clients") }
            TextButton { theme: s.theme; visible: google.status === "ready" || google.status === "expired"; text: i18n.tr("google.signIn"); primary: true; tint: s.theme.accent; onClicked: google.signIn() }
            TextButton { theme: s.theme; visible: google.status === "waiting"; text: i18n.tr("act.cancel"); onClicked: google.cancelSignIn() }
            TextButton { theme: s.theme; visible: google.calendars.length > 0; text: i18n.tr("google.signOut"); onClicked: google.signOut() }
            Text { anchors.verticalCenter: parent.verticalCenter; text: google.status === "none" || google.status === "ready" ? "" : i18n.tr("google." + google.status); color: google.status === "ok" ? s.theme.ok : google.status === "expired" ? s.theme.danger : s.theme.dim; font.family: s.theme.font; font.pixelSize: 11 }
        }
        Hint { visible: text !== ""; text: google.message !== "" ? google.message : google.status === "none" ? i18n.tr("google.hint") : ""; color: google.message !== "" ? s.theme.warn : s.theme.dim }
        Switches {
            visible: google.calendars.length > 0
            Repeater {
                model: google.calendars
                Toggle {
                    required property var modelData
                    width: s.colW
                    theme: s.theme
                    label: modelData.name
                    checked: modelData.on
                    onToggled: v => google.show(modelData.id, v)
                }
            }
        }
        ChipRow {
            visible: google.calendars.length > 0
            label: i18n.tr("set.calTarget")
            current: settings.calTarget
            options: [{ id: "", label: i18n.tr("set.calHere") }].concat(google.calendars.filter(c => c.writable).map(c => ({ id: c.id, label: c.name })))
            onPicked: id => settings.calTarget = id
        }
        Heading { text: i18n.tr("set.calSources") }
        Repeater {
            model: settings.calSources
            delegate: Item {
                id: src
                required property string modelData
                required property int index
                readonly property var part: modelData.split("|")
                readonly property string st: calendar.status[part.slice(2).join("|")] || "loading"
                width: s.width; height: 30
                function recolor(c) { settings.calSources = settings.calSources.map((x, i) => i === src.index ? src.part[0] + "|" + c + "|" + src.part.slice(2).join("|") : x); }
                Rectangle {
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    radius: s.theme.round(9)
                    color: src.part[1]
                    // A click goes to the next colour.
                    TapHandler { onTapped: src.recolor(s.calColors[(s.calColors.indexOf(src.part[1]) + 1) % s.calColors.length]) }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
                Label { x: 28; width: parent.width - 180; anchors.verticalCenter: parent.verticalCenter; text: src.part[0] }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("calst." + src.st); color: src.st === "bad" ? s.theme.danger : src.st === "ok" ? s.theme.ok : s.theme.dim; font.family: s.theme.font; font.pixelSize: 11 }
                    IconButton { theme: s.theme; icon: "repeat"; size: 26; iconSize: 14; tint: s.theme.dim; onClicked: calendar.refresh() }
                    IconButton { theme: s.theme; icon: "close"; size: 26; iconSize: 12; tint: s.theme.danger; onClicked: settings.calSources = settings.calSources.filter((x, i) => i !== src.index) }
                }
            }
        }
        Row {
            id: calRow
            width: s.width
            spacing: 8
            function add(name, address) {
                address = address.trim();
                if (address === "") return;
                name = name.trim().replace(/\|/g, " ") || (/^[a-z]+:/i.test(address) ? "Calendar " + (settings.calSources.length + 1) : address.split("/").pop());
                settings.calSources = Array.from(settings.calSources).concat([name + "|" + s.calColors[settings.calSources.length % s.calColors.length] + "|" + address]);
                calName.text = "";
                calUrl.text = "";
            }
            Field { id: calName; theme: s.theme; width: 110; placeholder: i18n.tr("set.calName"); onAccepted: calUrl.input.forceActiveFocus() }
            Field { id: calUrl; theme: s.theme; width: parent.width - 110 - 38 - calFile.width - 24; placeholder: i18n.tr("set.calUrl"); onAccepted: calRow.add(calName.text, text) }
            IconButton { theme: s.theme; icon: "plus"; size: 30; filled: true; onClicked: calRow.add(calName.text, calUrl.text) }
            TextButton { id: calFile; theme: s.theme; implicitHeight: 30; text: i18n.tr("set.calFile"); onClicked: calRow.add(calName.text, s.pick(() => windowHelper.pickCalendar(i18n.tr("set.calSources")))) }
        }
        Hint { text: i18n.tr("set.calHint") }
        ColorSetting { key: "calOwnColor"; allowNone: false; label: i18n.tr("set.calOwn") }
        Switches {
            Switch { key: "calRemind"; label: i18n.tr("set.calRemind") }
            Switch { key: "notifyEvents"; label: i18n.tr("set.notifyEvents") }
            Switch { key: "weekNumbers"; label: i18n.tr("set.weekNumbers") }
        }
        NumberRow { visible: settings.calRemind; key: "calMinutes"; label: i18n.tr("set.calMinutes"); from: 0; to: 120; step: 5; unit: " min" }
        ChipRow { label: i18n.tr("set.weekStart"); current: settings.weekStart; options: s.choices(["monday", "sunday", "saturday"], "week."); onPicked: id => settings.weekStart = id }
    }
    readonly property var calColors: ["#ff6b6b", "#ff9f43", "#ffd23f", "#4cd964", "#2ec4b6", "#4f8cff", "#a86bff", "#ff5fa2"]

    // ---- music ----
    Column {
        visible: s.section === "music"
        width: s.width
        spacing: 10
        Switches {
            Switch { key: "lyrics"; label: i18n.tr("set.lyrics") }
            Switch { key: "lyricsFill"; label: i18n.tr("set.lyricsFill") }
        }
        NumberRow { key: "lyricsSize"; label: i18n.tr("set.lyricsSize"); from: 12; to: 28; unit: " px" }
        NumberRow { key: "lyricsWidth"; label: i18n.tr("set.lyricsWidth"); from: 120; to: 420; step: 10; unit: " px" }
        ChipRow { label: i18n.tr("set.lyricsAlign"); current: settings.lyricsAlign; options: s.choices(["left", "center"], "align."); onPicked: id => settings.lyricsAlign = id }
        Hint { text: i18n.tr("set.lyricsHint") }
        ChipRow { label: i18n.tr("set.coverStyle"); current: settings.coverStyle; options: s.choices(["square", "circle", "vinyl"], "cover."); onPicked: id => settings.coverStyle = id }
        ChipRow { label: i18n.tr("set.mediaPart"); current: settings.mediaPart; options: s.choices(["bars", "cover", "both"], "mpart."); onPicked: id => settings.mediaPart = id }
        ChipRow { label: i18n.tr("set.barStyle"); current: settings.barStyle; options: s.choices(["bars", "wave", "dots"], "bars."); onPicked: id => settings.barStyle = id }
        NumberRow { key: "barCount"; label: i18n.tr("set.barCount"); from: 3; to: 12 }
    }

    // ---- more ----
    Column {
        visible: s.section === "more"
        width: s.width
        spacing: 10
        Switches {
            Switch { key: "clipboardHistory"; label: i18n.tr("set.clipboard") }
            Switch { key: "focusGuard"; label: i18n.tr("set.focusGuard") }
        }
        NumberRow { key: "breakMinutes"; label: i18n.tr("set.breakMinutes"); from: 1; to: 30; unit: " min" }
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
        Row {
            spacing: 8
            TextButton { theme: s.theme; text: i18n.tr("set.export"); onClicked: { var p = s.pick(() => windowHelper.pickSettings(i18n.tr("set.export"), true)); if (p !== "") settings.exportTo(p); } }
            TextButton { theme: s.theme; text: i18n.tr("set.import"); onClicked: { var p = s.pick(() => windowHelper.pickSettings(i18n.tr("set.import"), false)); if (p !== "") settings.importFrom(p); } }
            TextButton {
                id: resetAll
                property bool sure: false
                theme: s.theme
                tint: s.theme.danger
                text: i18n.tr(sure ? "set.sure" : "set.resetAll")
                onClicked: { if (sure) settings.reset(); sure = !sure; sureTimer.restart(); }
                Timer { id: sureTimer; interval: 3000; onTriggered: resetAll.sure = false }
            }
        }
        Hint { text: i18n.tr("set.about").replace("%1", appVersion) }
    }
}
