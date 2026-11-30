import QtQuick

// The character: shape, outfit, eyes, colours and pictures
Column {
    id: s
    spacing: 10

    Rectangle {
        width: s.width; height: 92
        radius: Theme.round(12)
        color: Theme.chip
        AgentChar { id: demo; anchors.centerIn: parent; anchors.verticalCenterOffset: 6; scale: 2.6; agent: ""; agentState: "idle" }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: demo.wake() }
    }
    ChipSetting { label: i18n.tr("set.avatar"); current: settings.avatarStyle; options: i18n.options(["square", "round", "cat", "blob", "ghost", "bunny", "bear", "robot"], "avatar."); onPicked: id => settings.avatarStyle = id }
    ChipSetting { label: i18n.tr("set.outfit"); current: settings.outfit; options: i18n.options(["auto", "none", "beanie", "cap", "crown", "party", "bow", "headphones", "glasses", "halo", "flower", "santa", "witch"], "outfit."); onPicked: id => settings.outfit = id }
    ColorSetting { key: "eyeColor"; allowNone: false; label: i18n.tr("set.eyes") }
    SwitchGrid {
        SwitchSetting { key: "blink"; label: i18n.tr("set.blink") }
        SwitchSetting { key: "followCursor"; label: i18n.tr("set.follow") }
        SwitchSetting { key: "dance"; label: i18n.tr("set.dance") }
    }
    NumberSetting { key: "sleepMinutes"; label: i18n.tr("set.sleep"); from: 0; to: 60; unit: " min" }
    SettingHeading { text: i18n.tr("set.avatarImages") }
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
                agent: lookRow.modelData.id
                agentState: lookRow.modelData.id === "" ? "idle" : ""
            }
            Text {
                x: 38
                anchors.verticalCenter: parent.verticalCenter
                text: lookRow.modelData.name
                color: Theme.text
                font.family: Theme.font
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
                        radius: Theme.round(8)
                        color: modelData === "" ? (Theme.agentColors[lookRow.modelData.id] || "#9aa0a6") : modelData
                        border.width: on ? 2 : 0
                        border.color: Theme.text
                        TapHandler { onTapped: settings.setEntry("agentColors", lookRow.key, sw.modelData) }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
                TextButton {
                    implicitHeight: 24
                    text: i18n.tr("set.pickImage")
                    onClicked: {
                        var p = windowHelper.pickImage(lookRow.modelData.name);
                        if (p !== "") settings.setEntry("avatarImages", lookRow.key, p);
                    }
                }
                IconButton {
                    visible: settings.avatarImages[lookRow.key] !== undefined
                    icon: "close"; size: 24; iconSize: 12; tint: Theme.danger
                    onClicked: settings.setEntry("avatarImages", lookRow.key, "")
                }
            }
        }
    }
}
