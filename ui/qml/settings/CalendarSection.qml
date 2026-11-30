import QtQuick

// Google account, calendar addresses and reminders
Column {
    id: s
    readonly property var calColors: ["#ff6b6b", "#ff9f43", "#ffd23f", "#4cd964", "#2ec4b6", "#4f8cff", "#a86bff", "#ff5fa2"]
    spacing: 10

    SettingHeading { text: i18n.tr("set.google") }
    Row {
        spacing: 8
        TextButton { visible: google.status === "none"; text: i18n.tr("google.client"); primary: true; tint: Theme.accent; onClicked: { var p = windowHelper.pickJson(i18n.tr("google.client")); if (p !== "") google.loadClient(p); } }
        TextButton { visible: google.status === "none"; icon: "link"; text: i18n.tr("google.console"); onClicked: Qt.openUrlExternally("https://console.cloud.google.com/auth/clients") }
        TextButton { visible: google.status === "ready" || google.status === "expired"; text: i18n.tr("google.signIn"); primary: true; tint: Theme.accent; onClicked: google.signIn() }
        TextButton { visible: google.status === "waiting"; text: i18n.tr("act.cancel"); onClicked: google.cancelSignIn() }
        TextButton { visible: google.calendars.length > 0; text: i18n.tr("google.signOut"); onClicked: google.signOut() }
        Text { anchors.verticalCenter: parent.verticalCenter; text: google.status === "none" || google.status === "ready" ? "" : i18n.tr("google." + google.status); color: google.status === "ok" ? Theme.ok : google.status === "expired" ? Theme.danger : Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
    }
    SettingHint { visible: text !== ""; text: google.message !== "" ? google.message : google.status === "none" ? i18n.tr("google.hint") : ""; color: google.message !== "" ? Theme.warn : Theme.dim }
    SwitchGrid {
        visible: google.calendars.length > 0
        Repeater {
            model: google.calendars
            Toggle {
                required property var modelData
                width: (s.width - 28) / 2
                label: modelData.name
                checked: modelData.on
                onToggled: v => google.show(modelData.id, v)
            }
        }
    }
    ChipSetting {
        visible: google.calendars.length > 0
        label: i18n.tr("set.calTarget")
        current: settings.calTarget
        options: [{ id: "", label: i18n.tr("set.calHere") }].concat(google.calendars.filter(c => c.writable).map(c => ({ id: c.id, label: c.name })))
        onPicked: id => settings.calTarget = id
    }
    SettingHeading { text: i18n.tr("set.calSources") }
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
                radius: Theme.round(9)
                color: src.part[1]
                // A click goes to the next colour.
                TapHandler { onTapped: src.recolor(s.calColors[(s.calColors.indexOf(src.part[1]) + 1) % s.calColors.length]) }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            SettingLabel { x: 28; width: parent.width - 180; anchors.verticalCenter: parent.verticalCenter; text: src.part[0] }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Text { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("calst." + src.st); color: src.st === "bad" ? Theme.danger : src.st === "ok" ? Theme.ok : Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
                IconButton { icon: "repeat"; size: 26; iconSize: 14; tint: Theme.dim; onClicked: calendar.refresh() }
                IconButton { icon: "close"; size: 26; iconSize: 12; tint: Theme.danger; onClicked: settings.calSources = settings.calSources.filter((x, i) => i !== src.index) }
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
        Field { id: calName; width: 110; placeholder: i18n.tr("set.calName"); onAccepted: calUrl.input.forceActiveFocus() }
        Field { id: calUrl; width: parent.width - 110 - 38 - calFile.width - 24; placeholder: i18n.tr("set.calUrl"); onAccepted: calRow.add(calName.text, text) }
        IconButton { icon: "plus"; size: 30; filled: true; onClicked: calRow.add(calName.text, calUrl.text) }
        TextButton { id: calFile; implicitHeight: 30; text: i18n.tr("set.calFile"); onClicked: calRow.add(calName.text, windowHelper.pickCalendar(i18n.tr("set.calSources"))) }
    }
    SettingHint { text: i18n.tr("set.calHint") }
    ColorSetting { key: "calOwnColor"; allowNone: false; label: i18n.tr("set.calOwn") }
    SwitchGrid {
        SwitchSetting { key: "calRemind"; label: i18n.tr("set.calRemind") }
        SwitchSetting { key: "notifyEvents"; label: i18n.tr("set.notifyEvents") }
        SwitchSetting { key: "weekNumbers"; label: i18n.tr("set.weekNumbers") }
    }
    NumberSetting { visible: settings.calRemind; key: "calMinutes"; label: i18n.tr("set.calMinutes"); from: 0; to: 120; step: 5; unit: " min" }
    ChipSetting { label: i18n.tr("set.weekStart"); current: settings.weekStart; options: i18n.options(["monday", "sunday", "saturday"], "week."); onPicked: id => settings.weekStart = id }
}
