import QtQuick

// Where the island is, how it opens and what it shows when closed
Column {
    id: s
    readonly property bool reordering: islandRow.dragging
    spacing: 10

    SwitchGrid {
        SwitchSetting { key: "floating"; label: i18n.tr("set.floating") }
        SwitchSetting { key: "autoHide"; label: i18n.tr("set.autoHide") }
        SwitchSetting { key: "hideOnFullscreen"; label: i18n.tr("set.hideFullscreen") }
        SwitchSetting { key: "systemInIsland"; label: i18n.tr("set.sysIsland") }
    }
    NumberSetting { visible: settings.floating; key: "edgeGap"; label: i18n.tr("set.gap"); from: 0; to: 60; unit: " px" }
    ChipSetting { label: i18n.tr("set.position"); current: settings.position; options: i18n.options(["left", "center", "right"], "pos."); onPicked: id => settings.position = id }
    ChipSetting { label: i18n.tr("set.openOn"); current: settings.openOn; options: i18n.options(["hover", "click"], "on."); onPicked: id => settings.openOn = id }
    NumberSetting { visible: settings.openOn === "hover"; key: "hoverDelay"; label: i18n.tr("set.hoverDelay"); from: 0; to: 1000; step: 10; unit: " ms" }
    NumberSetting { key: "closeDelay"; label: i18n.tr("set.closeDelay"); from: 100; to: 3000; step: 50; unit: " ms" }
    NumberSetting { key: "islandHeight"; label: i18n.tr("set.islandHeight"); from: 28; to: 56; unit: " px" }
    NumberSetting { key: "islandSpacing"; label: i18n.tr("set.islandSpacing"); from: 4; to: 32; unit: " px" }
    NumberSetting { key: "openWidth"; label: i18n.tr("set.openWidth"); from: 520; to: 760; step: 10; unit: " px" }
    NumberSetting { key: "maxHeight"; label: i18n.tr("set.maxHeight"); from: 300; to: 560; step: 10; unit: " px" }
    SettingHeading { text: i18n.tr("set.peeks") }
    SwitchGrid {
        SwitchSetting { key: "peekAgents"; label: i18n.tr("set.peekAgents") }
        SwitchSetting { key: "peekMedia"; label: i18n.tr("set.peekMedia") }
        SwitchSetting { key: "peekVolume"; label: i18n.tr("set.peekVolume") }
        SwitchSetting { key: "peekEvents"; label: i18n.tr("set.peekEvents") }
    }
    NumberSetting { key: "peekSeconds"; label: i18n.tr("set.peekSeconds"); from: 2; to: 30; unit: " s" }
    ChipSetting {
        visible: windowHelper.screens.length > 1
        label: i18n.tr("set.screen")
        current: windowHelper.screens.indexOf(settings.screen) >= 0 ? settings.screen : ""
        options: [{ id: "", label: i18n.tr("set.screenAuto") }].concat(windowHelper.screens.map(n => ({ id: n, label: n })))
        onPicked: id => settings.screen = id
    }
    SettingHeading { text: i18n.tr("set.islandOrder") }
    ReorderRow {
        id: islandRow
        ids: settings.islandOrder
        spacing: 6
        onReordered: order => settings.islandOrder = order
        itemDelegate: Component {
            Rectangle {
                property string tid: ""
                property bool ghost: false
                readonly property bool off: settings.islandHidden.indexOf(tid) >= 0
                opacity: off && !ghost ? 0.45 : 1
                TapHandler {
                    enabled: !parent.ghost
                    onTapped: {
                        var id = parent.tid;
                        settings.islandHidden = parent.off ? settings.islandHidden.filter(x => x !== id) : Array.from(settings.islandHidden).concat([id]);
                    }
                }
                width: lab.implicitWidth + 14; height: 26
                radius: Theme.round(13)
                color: ghost ? Theme.accent : Theme.chip
                Text {
                    id: lab
                    anchors.centerIn: parent
                    text: i18n.tr("part." + parent.tid)
                    color: parent.ghost ? Theme.accentText : Theme.text
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.strikeout: parent.off
                }
            }
        }
    }
    SettingHint { text: i18n.tr("set.dragHint") }
}
