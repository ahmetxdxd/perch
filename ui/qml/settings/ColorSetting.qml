import QtQuick

// A colour
Item {
    id: cs
    property string key
    property alias label: csLabel.text
    property alias allowNone: csColors.allowNone
    width: parent.width
    height: Math.max(26, csColors.height)
    SettingLabel { id: csLabel; y: 5 }
    ColorRow {
        id: csColors
        x: 138
        y: 1
        width: parent.width - x
        current: settings[cs.key]
        onPicked: c => settings.put(cs.key, c)
    }
}
