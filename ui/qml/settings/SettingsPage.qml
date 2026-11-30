import QtQuick

// All settings, in sections. Used in the island, and with a list of sections at the side in
// the settings window.
Column {
    id: s
    property string section: "look"
    property bool windowed: false
    signal windowWanted()
    readonly property var sections: ["look", "character", "island", "home", "pages", "clock", "calendar", "music", "actions", "agents", "more"]
    readonly property bool reordering: page.item !== null && page.item.reordering === true
    spacing: 10

    Item {
        visible: !s.windowed
        width: s.width
        height: tabs.height
        Chips {
            id: tabs
            width: parent.width - 36
            options: i18n.options(s.sections, "sec.")
            current: s.section
            onPicked: id => s.section = id
        }
        IconButton { anchors.right: parent.right; icon: "size"; tint: Theme.accent; onClicked: s.windowWanted() }
    }
    // Only the section that is shown exists.
    Loader {
        id: page
        width: s.width
        sourceComponent: ({ look: look, character: character, island: island, home: home, pages: pages, clock: clock, calendar: cal,
                            music: music, actions: act, agents: agents, more: more })[s.section]
    }
    Component { id: look; LookSection {} }
    Component { id: character; CharacterSection {} }
    Component { id: island; IslandSection {} }
    Component { id: home; HomeSection {} }
    Component { id: pages; PagesSection {} }
    Component { id: clock; ClockSection {} }
    Component { id: cal; CalendarSection {} }
    Component { id: music; MusicSection {} }
    Component { id: act; ActionsSection {} }
    Component { id: agents; AgentsSection {} }
    Component { id: more; MoreSection {} }
}
