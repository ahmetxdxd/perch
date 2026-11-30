import QtQuick

// Notifications of agents and their hooks
Column {
    id: s
    spacing: 10

    SwitchGrid {
        SwitchSetting { key: "answerHere"; label: i18n.tr("set.answerHere") }
        SwitchSetting { key: "notifyWaiting"; label: i18n.tr("set.notifyWaiting") }
        SwitchSetting { key: "notifyDone"; label: i18n.tr("set.notifyDone") }
        SwitchSetting { key: "sound"; label: i18n.tr("set.sound") }
    }
    SoundSetting { visible: settings.sound; key: "soundWaiting"; label: i18n.tr("set.soundWaiting") }
    SoundSetting { visible: settings.sound; key: "soundDone"; label: i18n.tr("set.soundDone") }
    SettingHeading { text: i18n.tr("set.hooks") }
    Repeater {
        model: agentScan.agents.filter(x => x.hooks && x.installed)
        delegate: Item {
            id: conn
            required property var modelData
            width: s.width; height: 32
            AgentChar { x: 3; anchors.verticalCenter: parent.verticalCenter; agent: conn.modelData.id; agentState: "" }
            Text {
                x: 38
                anchors.verticalCenter: parent.verticalCenter
                text: conn.modelData.name
                color: Theme.text; font.family: Theme.font; font.pixelSize: 12
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Text {
                    visible: conn.modelData.connected
                    anchors.verticalCenter: parent.verticalCenter
                    text: i18n.tr("agents.connected")
                    color: Theme.ok; font.family: Theme.font; font.pixelSize: 12
                }
                TextButton {
                    primary: !conn.modelData.connected
                    tint: primary ? Theme.accent : Theme.text
                    text: i18n.tr(conn.modelData.connected ? "agents.disconnect" : "agents.connect")
                    onClicked: agentScan.setHooks(conn.modelData.id, !conn.modelData.connected)
                }
            }
        }
    }
    SettingHint { text: agentScan.message !== "" ? agentScan.message : i18n.tr("set.hooksHint") }
}
