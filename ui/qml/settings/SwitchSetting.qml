import QtQuick

// One setting to turn on and off, in a SwitchGrid
Toggle {
    property string key
    width: (parent.width - 28) / 2
    checked: settings[key] === true
    onToggled: v => settings.put(key, v)
}
