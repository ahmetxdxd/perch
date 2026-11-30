import QtQuick

// Colours, shapes, fills, motion and saved looks
Column {
    id: s
    spacing: 10

    ChipSetting { label: i18n.tr("set.theme"); current: settings.theme; options: i18n.options(["glass", "pixel", "minimal", "terminal", "midnight", "frost", "candy", "paper", "desktop"], "theme."); onPicked: id => settings.theme = id }
    ChipSetting { label: i18n.tr("set.accent"); current: settings.accentMode; options: i18n.options(["theme", "system", "cover", "custom"], "accent."); onPicked: id => settings.accentMode = id }
    ColorSetting { visible: settings.accentMode === "custom"; key: "accentColor"; allowNone: false; label: "" }
    ColorSetting { key: "backColor"; label: i18n.tr("set.back") }
    ColorSetting { key: "textColor"; label: i18n.tr("set.text") }
    ColorSetting { key: "borderColor"; label: i18n.tr("set.border") }
    NumberSetting { key: "borderWidth"; label: i18n.tr("set.borderWidth"); from: 0; to: 6; unit: " px"; none: i18n.tr("set.asTheme") }
    NumberSetting { key: "radius"; label: i18n.tr("set.radius"); from: 0; to: 48; unit: " px"; none: i18n.tr("set.asTheme") }
    NumberSetting { key: "opacity"; label: i18n.tr("set.opacity"); from: 0; to: 100; unit: " %"; none: i18n.tr("set.asTheme") }
    NumberSetting { key: "uiScale"; label: i18n.tr("set.scale"); from: 70; to: 160; step: 5; unit: " %" }
    SwitchGrid {
        SwitchSetting { key: "blur"; label: i18n.tr("set.blur") }
    }
    ChipSetting { label: i18n.tr("set.fill"); current: settings.fill; options: i18n.options(["plain", "gradient", "image", "cover"], "fill."); onPicked: id => settings.fill = id }
    ColorSetting { visible: settings.fill === "gradient"; key: "gradientColor"; allowNone: false; label: i18n.tr("set.gradient") }
    SwitchGrid {
        visible: settings.fill === "gradient"
        SwitchSetting { key: "gradientAcross"; label: i18n.tr("set.gradientAcross") }
    }
    Item {
        visible: settings.fill === "image"
        width: s.width; height: 28
        SettingLabel { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.image") }
        TextButton {
            id: pickFill
            x: 138
            text: i18n.tr("set.pick")
            onClicked: {
                var p = windowHelper.pickImage(i18n.tr("set.image"));
                if (p !== "") settings.fillImage = p;
            }
        }
        SettingHint { x: pickFill.x + pickFill.width + 10; width: parent.width - x; wrapMode: Text.NoWrap; elide: Text.ElideMiddle; anchors.verticalCenter: parent.verticalCenter; text: settings.fillImage }
    }
    NumberSetting { visible: settings.fill === "image" || settings.fill === "cover"; key: "fillDim"; label: i18n.tr("set.fillDim"); from: 0; to: 95; unit: " %" }
    ChipSetting { label: i18n.tr("set.effect"); current: settings.effect; options: i18n.options(["none", "live", "stars", "snow", "rain", "bubbles", "embers", "aurora"], "effect."); onPicked: id => settings.effect = id }
    NumberSetting { visible: settings.effect !== "none" && settings.effect !== "aurora"; key: "effectAmount"; label: i18n.tr("set.effectAmount"); from: 4; to: 60 }
    ChipSetting { label: i18n.tr("set.motion"); current: settings.motion; options: i18n.options(["off", "calm", "normal", "fast", "bouncy"], "motion."); onPicked: id => settings.motion = id }
    Item {
        width: s.width; height: 30
        SettingLabel { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.font") }
        Field { id: fontSearch; x: 138; width: parent.width - x - (fontReset.visible ? fontReset.width + 8 : 0); placeholder: settings.fontFamily || i18n.tr("set.fontSearch") }
        TextButton { id: fontReset; visible: settings.fontFamily !== ""; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("set.fontDefault"); onClicked: settings.fontFamily = "" }
    }
    Flow {
        visible: fontSearch.text.trim() !== ""
        x: 138
        width: s.width - x
        spacing: 6
        Repeater {
            model: fontSearch.text.trim() === "" ? [] : windowHelper.fonts().filter(f => f.toLowerCase().indexOf(fontSearch.text.trim().toLowerCase()) >= 0).slice(0, 14)
            TextButton {
                required property string modelData
                text: modelData
                onClicked: { settings.fontFamily = modelData; fontSearch.text = ""; }
            }
        }
    }
    SettingHeading { text: i18n.tr("set.looks") }
    Flow {
        width: s.width
        spacing: 6
        Repeater {
            model: Object.keys(settings.looks)
            Row {
                id: lookItem
                required property string modelData
                spacing: 0
                TextButton { text: lookItem.modelData; onClicked: settings.applyLook(lookItem.modelData) }
                IconButton { icon: "close"; size: 28; iconSize: 11; tint: Theme.dim; onClicked: settings.setEntry("looks", lookItem.modelData, "") }
            }
        }
    }
    Row {
        spacing: 8
        Field { id: lookName; width: 190; placeholder: i18n.tr("set.lookName"); onAccepted: saveLook.clicked() }
        TextButton {
            id: saveLook
            implicitHeight: 30
            text: i18n.tr("set.saveLook")
            enabled: lookName.text.trim() !== ""
            onClicked: { settings.saveLook(lookName.text); lookName.text = ""; }
        }
        TextButton { implicitHeight: 30; tint: Theme.dim; text: i18n.tr("set.resetLook"); onClicked: settings.reset(true) }
    }
}
