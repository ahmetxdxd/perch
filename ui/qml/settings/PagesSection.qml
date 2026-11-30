import QtQuick

// Which pages and measurements there are
Column {
    id: s
    spacing: 10

    ChipSetting {
        label: i18n.tr("set.defaultTab")
        current: settings.defaultTab
        options: i18n.options(["home", "agents", "ask", "media", "calendar", "tools", "focus", "system"], "tab.")
        onPicked: id => settings.defaultTab = id
    }
    SettingHeading { text: i18n.tr("set.widgets") }
    SwitchGrid {
        SwitchSetting { key: "showClock"; label: i18n.tr("set.clock") }
        SwitchSetting { key: "showWeather"; label: i18n.tr("set.weather") }
        SwitchSetting { key: "showAgents"; label: i18n.tr("set.agents") }
        SwitchSetting { key: "showAsk"; label: i18n.tr("set.askPage") }
        SwitchSetting { key: "showMedia"; label: i18n.tr("set.media") }
        SwitchSetting { key: "showCalendar"; label: i18n.tr("set.calendar") }
        SwitchSetting { key: "showTools"; label: i18n.tr("set.tools") }
        SwitchSetting { key: "showFocus"; label: i18n.tr("set.focusPage") }
        SwitchSetting { key: "showSystem"; label: i18n.tr("set.system") }
        SwitchSetting { key: "showBattery"; label: i18n.tr("set.battery") }
        SwitchSetting { key: "showRadios"; label: i18n.tr("set.radios") }
    }
    SettingHeading { text: i18n.tr("set.measure") }
    SwitchGrid {
        SwitchSetting { key: "sysCpu"; label: i18n.tr("sys.cpu") }
        SwitchSetting { key: "sysRam"; label: i18n.tr("sys.ram") }
        SwitchSetting { key: "sysDisk"; label: i18n.tr("sys.disk") }
        SwitchSetting { key: "sysNet"; label: i18n.tr("sys.net") }
        SwitchSetting { key: "sysTemp"; label: i18n.tr("sys.temp") }
    }
}
