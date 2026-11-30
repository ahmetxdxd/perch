import QtQuick

// The settings with room to breathe: sections at the side, changes show in the island at once.
Window {
    id: win
    signal closed()
    title: i18n.tr("set.title")
    width: 860
    height: 640
    minimumWidth: 700
    minimumHeight: 420
    // An ordinary window, not one that belongs to the island
    transientParent: null
    color: Qt.alpha(Theme.base, 1)
    onClosing: closed()
    readonly property var icons: ({ look: "eye", character: "agents", island: "minus", home: "home", pages: "copy", clock: "focus",
                                    calendar: "calendar", music: "media", actions: "bolt", agents: "terminal", more: "settings" })

    Column {
        id: side
        x: 14; y: 18
        width: 172
        spacing: 3
        Repeater {
            model: page.sections
            Rectangle {
                id: entry
                required property string modelData
                readonly property bool on: page.section === modelData
                width: side.width; height: 38
                radius: Theme.round(10)
                color: on ? Theme.chipHover : hov.hovered ? Theme.chip : "transparent"
                Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: win.icons[entry.modelData]; size: 17; color: entry.on ? Theme.accent : Theme.dim }
                Text { x: 42; anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("sec." + entry.modelData); color: Theme.text; font.family: Theme.font; font.pixelSize: 13; font.weight: entry.on ? Font.DemiBold : Font.Normal }
                HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { page.section = entry.modelData; flick.contentY = 0; } }
            }
        }
    }
    Rectangle { x: 200; width: 1; height: parent.height; color: Theme.chip }
    Flickable {
        id: flick
        x: 226; y: 18
        width: parent.width - x - 22
        height: parent.height - y
        contentHeight: page.implicitHeight + 24
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        SettingsPage { id: page; width: flick.width - 12; windowed: true }
        Rectangle {
            parent: flick
            visible: flick.contentHeight > flick.height + 1
            x: flick.width - width
            y: flick.visibleArea.yPosition * flick.height
            width: 4
            height: Math.max(20, flick.visibleArea.heightRatio * flick.height)
            radius: Theme.round(2)
            color: Theme.dim
            opacity: flick.moving ? 0.8 : 0.35
        }
    }
    Shortcut { sequence: "Escape"; onActivated: win.close() }
}
