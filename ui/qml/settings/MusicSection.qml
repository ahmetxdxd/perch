import QtQuick

// Lyrics, cover and moving bars
Column {
    id: s
    spacing: 10

    SwitchGrid {
        SwitchSetting { key: "lyrics"; label: i18n.tr("set.lyrics") }
        SwitchSetting { key: "lyricsFill"; label: i18n.tr("set.lyricsFill") }
    }
    NumberSetting { key: "lyricsSize"; label: i18n.tr("set.lyricsSize"); from: 12; to: 28; unit: " px" }
    NumberSetting { key: "lyricsWidth"; label: i18n.tr("set.lyricsWidth"); from: 120; to: 420; step: 10; unit: " px" }
    ChipSetting { label: i18n.tr("set.lyricsAlign"); current: settings.lyricsAlign; options: i18n.options(["left", "center"], "align."); onPicked: id => settings.lyricsAlign = id }
    SettingHint { text: i18n.tr("set.lyricsHint") }
    ChipSetting { label: i18n.tr("set.coverStyle"); current: settings.coverStyle; options: i18n.options(["square", "circle", "vinyl"], "cover."); onPicked: id => settings.coverStyle = id }
    ChipSetting { label: i18n.tr("set.mediaPart"); current: settings.mediaPart; options: i18n.options(["bars", "cover", "both"], "mpart."); onPicked: id => settings.mediaPart = id }
    ChipSetting { label: i18n.tr("set.barStyle"); current: settings.barStyle; options: i18n.options(["bars", "wave", "dots"], "bars."); onPicked: id => settings.barStyle = id }
    NumberSetting { key: "barCount"; label: i18n.tr("set.barCount"); from: 3; to: 12 }
}
