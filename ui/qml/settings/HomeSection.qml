import QtQuick

// Widgets of the home page
Column {
    id: s
    spacing: 10

    SettingHint { text: i18n.tr("set.homeHint") }
    SettingHeading { text: i18n.tr("set.homeWidgets") }
    Flow {
        width: s.width
        spacing: 6
        Repeater {
            model: Object.keys(homeInfo.sizesOf)
            TextButton {
                required property string modelData
                readonly property bool on: homeInfo.items.some(x => x.id === modelData)
                primary: on
                tint: on ? Theme.accent : Theme.text
                text: i18n.tr("widget." + modelData)
                onClicked: on ? homeInfo.removeWidget(modelData) : homeInfo.addWidget(modelData)
            }
        }
    }
    SettingHeading { text: i18n.tr("set.homePresets") }
    Flow {
        width: s.width
        spacing: 6
        Repeater {
            model: Object.keys(homeInfo.presets)
            TextButton {
                required property string modelData
                text: i18n.tr("preset." + modelData)
                onClicked: settings.homeWidgets = homeInfo.presets[modelData]
            }
        }
    }
    // Knows the widgets; shown here as a preview.
    HomePage {
        id: homeInfo
        now: new Date()
        enabled: false
        width: s.width
        opacity: 0.9
    }
}
