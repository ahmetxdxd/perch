import QtQuick

// A sound of the desktop, or a file
ChipSetting {
    id: sr
    property string key
    readonly property bool own: settings[key].startsWith("/")
    current: own ? "own" : settings[key]
    options: i18n.options(["message-attention", "message-new-instant", "complete", "bell", "dialog-information", "dialog-warning"], "snd.")
        .concat([{ id: "own", label: own ? settings[key].split("/").pop() : i18n.tr("set.ownSound") }])
    onPicked: id => {
        var v = id === "own" ? windowHelper.pickSound(sr.label) : id;
        if (v !== "") settings.put(key, v);
    }
}
