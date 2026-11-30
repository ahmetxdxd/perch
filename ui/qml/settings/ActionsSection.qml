import QtQuick

// The user's actions and the clouds they upload to
Column {
    id: s
    Component.onCompleted: actions.refresh()
    property var editing: null
    spacing: 8

    SettingHint { text: i18n.tr("act.intro") }
    Repeater {
        model: s.editing === null ? actions.list : []
        delegate: Rectangle {
            id: actRow
            required property var modelData
            width: s.width; height: 40
            radius: Theme.round(10)
            color: actHover.hovered ? Theme.chipHover : Theme.chip
            HoverHandler { id: actHover }
            TapHandler { onTapped: s.editing = actRow.modelData }
            Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: actRow.modelData.icon; size: 17; color: Theme.accent }
            SettingLabel { x: 40; anchors.verticalCenter: parent.verticalCenter; width: 200; text: actRow.modelData.name }
            Text { x: 248; anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("when." + actRow.modelData.when) + " → " + i18n.tr("kind." + actRow.modelData.kind); color: Theme.dim; font.family: Theme.font; font.pixelSize: 11 }
            Row {
                visible: actHover.hovered
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                IconButton { icon: "chevron"; size: 26; iconSize: 14; rotation: 180; tint: Theme.dim; onClicked: actions.move(actRow.modelData.id, -1) }
                IconButton { icon: "chevron"; size: 26; iconSize: 14; tint: Theme.dim; onClicked: actions.move(actRow.modelData.id, 1) }
                IconButton { icon: "trash"; size: 26; iconSize: 14; tint: Theme.danger; onClicked: actions.remove(actRow.modelData.id) }
            }
        }
    }
    TextButton {
        visible: s.editing === null
        icon: "plus"
        text: i18n.tr("act.new")
        onClicked: s.editing = { icon: "bolt", when: "manual", kind: "agent", agent: actions.agents.length > 0 ? actions.agents[0].id : "", minutes: 15, at: "09:00" }
    }
    Loader {
        active: s.editing !== null
        visible: active
        width: s.width
        sourceComponent: ActionEditor {
            action: s.editing || ({})
            onSaved: a => { actions.save(a); s.editing = null; }
            onCancelled: s.editing = null
        }
    }
    SettingHeading { visible: s.editing === null && actions.presets.length > 0; text: i18n.tr("act.presets") }
    Flow {
        visible: s.editing === null
        width: s.width
        spacing: 6
        Repeater {
            model: actions.presets
            TextButton {
                required property var modelData
                icon: modelData.icon
                text: modelData.name
                // Opens the form, so that nothing starts to act unseen.
                onClicked: s.editing = modelData
            }
        }
    }
    SettingHeading { visible: s.editing === null; text: i18n.tr("act.clouds") }
    Row {
        visible: s.editing === null && actions.hasRclone
        spacing: 8
        TextButton { icon: "plus"; text: "Google Drive"; onClicked: actions.connectDrive("drive") }
        TextButton { icon: "plus"; text: "Dropbox"; onClicked: actions.connectDrive("dropbox") }
    }
    SettingHint { visible: s.editing === null; text: !actions.hasRclone ? i18n.tr("act.noRclone") : actions.drives.length > 0 ? i18n.tr("act.drives").replace("%1", actions.drives.map(d => d.slice(0, -1)).join(", ")) : i18n.tr("act.noDrive") }
    ChipSetting {
        visible: s.editing === null
        label: i18n.tr("act.drop")
        current: settings.dropAction
        options: [{ id: "", label: i18n.tr("act.keep") }].concat(actions.list.filter(a => a.when === "files").map(a => ({ id: a.id, label: a.name })))
        onPicked: id => settings.dropAction = id
    }
    SwitchGrid {
        visible: s.editing === null
        SwitchSetting { key: "peekActions"; label: i18n.tr("act.peek") }
        SwitchSetting { key: "notifyActions"; label: i18n.tr("act.notify") }
    }
}
