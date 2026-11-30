import QtQuick

// Everything else, and all settings as a file
Column {
    id: s
    spacing: 10

    SwitchGrid {
        SwitchSetting { key: "clipboardHistory"; label: i18n.tr("set.clipboard") }
        SwitchSetting { key: "focusGuard"; label: i18n.tr("set.focusGuard") }
    }
    NumberSetting { key: "breakMinutes"; label: i18n.tr("set.breakMinutes"); from: 1; to: 30; unit: " min" }
    SettingHeading { text: i18n.tr("set.links") }
    Flow {
        visible: settings.links.length > 0
        width: s.width
        spacing: 6
        Repeater {
            model: settings.links
            delegate: TextButton {
                required property string modelData
                required property int index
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
        Field { id: linkName; width: 130; placeholder: i18n.tr("set.linkName"); onAccepted: linkUrl.input.forceActiveFocus() }
        Field { id: linkUrl; width: parent.width - 130 - 46; placeholder: i18n.tr("set.linkUrl"); onAccepted: linkRow.addLink() }
        IconButton { icon: "plus"; size: 30; filled: true; onClicked: linkRow.addLink() }
    }
    Row {
        spacing: 8
        TextButton { text: i18n.tr("set.export"); onClicked: { var p = windowHelper.pickSettings(i18n.tr("set.export"), true); if (p !== "") settings.exportTo(p); } }
        TextButton { text: i18n.tr("set.import"); onClicked: { var p = windowHelper.pickSettings(i18n.tr("set.import"), false); if (p !== "") settings.importFrom(p); } }
        TextButton {
            id: resetAll
            property bool sure: false
            tint: Theme.danger
            text: i18n.tr(sure ? "set.sure" : "set.resetAll")
            onClicked: { if (sure) settings.reset(); sure = !sure; sureTimer.restart(); }
            Timer { id: sureTimer; interval: 3000; onTriggered: resetAll.sure = false }
        }
    }
    SettingHint { text: i18n.tr("set.about").replace("%1", appVersion) }
}
