import QtQuick

// Clock, time zones and weather
Column {
    id: s
    spacing: 10

    ChipSetting { label: i18n.tr("set.clockStyle"); current: settings.clockStyle; options: i18n.options(["digital", "thin", "stacked", "analog", "words"], "clock."); onPicked: id => settings.clockStyle = id }
    ChipSetting {
        label: i18n.tr("set.date")
        current: settings.dateFormat
        options: ["dddd, d MMMM", "ddd d MMM", "d MMMM yyyy", "dd.MM.yyyy", "MM/dd/yyyy", "yyyy-MM-dd"].map(f => ({ id: f, label: new Date().toLocaleDateString(Qt.locale("en_GB"), f) }))
        onPicked: id => settings.dateFormat = id
    }
    SwitchGrid {
        SwitchSetting { key: "use24h"; label: i18n.tr("set.h24") }
        SwitchSetting { key: "showSeconds"; label: i18n.tr("set.seconds") }
        SwitchSetting { key: "fahrenheit"; label: i18n.tr("set.fahrenheit") }
    }
    Item {
        width: s.width; height: 30
        SettingLabel { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.city") }
        Field {
            id: city
            x: 138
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
                font.family: Theme.font
                font.pixelSize: 11
                text: weather.status === "notfound" ? i18n.tr("set.cityNotFound")
                    : weather.status === "offline" ? i18n.tr("set.offline")
                    : weather.status === "loading" ? "…"
                    : weather.ok ? "✓ " + weather.place : ""
                color: weather.status === "notfound" ? Theme.danger : Theme.dim
            }
        }
    }
    SettingHeading { text: i18n.tr("set.zones") }
    Flow {
        visible: settings.zones.length > 0
        width: s.width
        spacing: 6
        Repeater {
            model: settings.zones
            TextButton {
                required property string modelData
                icon: "close"
                text: modelData.split("/").pop().replace(/_/g, " ")
                onClicked: settings.zones = settings.zones.filter(x => x !== modelData)
            }
        }
    }
    Field {
        id: zone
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
