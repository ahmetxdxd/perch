import QtQuick

Window {
    id: root
    // The layer surface has a fixed size and is transparent. Only the island itself takes
    // input, see updateShape.
    width: Math.ceil((openWidth + 100) * ui)
    height: Math.ceil((gap + pad + tabBarHeight + 12 + Math.max(430, settings.maxHeight) + pad + 40) * ui)
    color: "transparent"
    flags: Qt.FramelessWindowHint

    property bool open: false
    property bool userHidden: false     // hidden from the tray menu
    property string tab: "home"
    property string pendingTab: ""
    property double openedAt: 0
    property date now: new Date()
    property var peek: null             // { icon | agent, state, title, text, tab, level }

    readonly property bool hidden: userHidden || (settings.hideOnFullscreen && cursor.fullscreenHere)
    readonly property bool tucked: settings.autoHide && !open && peek === null && bridge.waiting === 0 && !nearby.hovered
    // Everything is laid out at its normal size and then scaled as a whole.
    readonly property real ui: settings.uiScale / 100
    readonly property int gap: settings.floating ? settings.edgeGap : 0
    readonly property bool notch: !settings.floating
    readonly property int pad: 16
    readonly property int openWidth: settings.openWidth
    readonly property int innerWidth: openWidth - 2 * pad
    readonly property int tabBarHeight: 30
    readonly property int contentHeight: {
        var page = { home: homePage, agents: agentsPage, ask: askPage, media: mediaPage, calendar: calendarPage, tools: toolsPage,
                     focus: focusPage, system: systemPage, settings: settingsPage }[tab];
        return Math.max(150, Math.min(tab === "agents" ? Math.max(430, settings.maxHeight) : settings.maxHeight, page ? page.implicitHeight + 4 : 0));
    }
    readonly property var pageSwitch: ({ media: "showMedia", agents: "showAgents", ask: "showAsk", calendar: "showCalendar", tools: "showTools",
                                         focus: "showFocus", system: "showSystem" })
    readonly property var tabIds: settings.tabOrder.filter(id => pageSwitch[id] === undefined || settings[pageSwitch[id]])
    // While something is dragged or typed, the island neither closes nor changes tabs.
    readonly property bool dragging: tabBar.dragging || settingsPage.reordering || homePage.editing
    readonly property bool editing: active && activeFocusItem !== null && activeFocusItem.cursorPosition !== undefined
    readonly property bool held: hover.hovered || windowHelper.choosing || editing || dragging || drop.containsDrag || toolsPage.zoneDrag
    readonly property bool sysAny: settings.sysCpu || settings.sysRam || settings.sysDisk || settings.sysNet || settings.sysTemp

    // Puts a new order of some entries into the full list, leaving the others in place.
    function mergeOrder(full, subset) {
        var out = [], k = 0;
        for (var i = 0; i < full.length; i++)
            out.push(subset.indexOf(full[i]) >= 0 ? subset[k++] : full[i]);
        return out;
    }

    onOpenChanged: {
        if (!open) {
            homePage.editing = false;
            island.forceActiveFocus();
            windowHelper.grabKeyboard(false);
            return;
        }
        openedAt = Date.now();
        pendingTab = "";
        // News lead to their page; otherwise the page from the settings opens.
        var want = peek !== null && peek.tab ? peek.tab : bridge.waiting > 0 ? "agents" : settings.defaultTab;
        tab = tabIds.indexOf(want) >= 0 ? want : "home";
        peek = null;
    }
    onHiddenChanged: {
        if (hidden) open = false;
        updateShape();
    }
    onTuckedChanged: updateShape()
    // A page that goes away takes the focus with it; the island keeps listening for Escape.
    onTabChanged: {
        island.forceActiveFocus();
        homePage.editing = false;
    }
    onUiChanged: updateShape()
    onWidthChanged: updateShape()
    onNotchChanged: updateShape()
    onGapChanged: updateShape()
    onTabIdsChanged: if (tabIds.indexOf(tab) < 0) tab = "home"
    onHeldChanged: held ? closeTimer.stop() : closeTimer.restart()
    // A click into another window ends typing.
    onActiveChanged: if (!active) island.forceActiveFocus()

    // Only measured while somebody looks
    Binding { target: agentScan; property: "active"; value: root.open && (root.tab === "agents" || root.tab === "settings") }
    Binding { target: radios; property: "active"; value: root.open && root.tab === "home" && settings.showRadios }
    readonly property bool sysOnHome: settings.homeWidgets.some(x => x.startsWith("system:"))
    Binding {
        target: sysinfo
        property: "active"
        value: !root.hidden && ((root.sysAny && settings.systemInIsland)
               || (root.open && settings.showSystem && ((root.sysAny && root.tab === "system") || (root.tab === "home" && root.sysOnHome))))
    }

    // ---- from the tray, shortcuts and the command line ----
    // Also a part of a page: "settings:calendar", "tools:actions"
    function openTab(name) {
        var id = name.split(":")[0], part = name.split(":")[1] || "";
        if (id === "settings" && settingsPage.sections.indexOf(part) >= 0) settingsPage.section = part;
        if (id === "tools" && part !== "") settings.toolsView = part;
        userHidden = false;
        open = true;
        if (tabIds.indexOf(id) >= 0) tab = id;
        graceClose.restart();
    }
    // A short text from an action or the command line
    function say(icon, title, text) { showPeek({ icon: icon, title: title, text: text, tab: "tools", level: 1 }); }
    function openSettings() { settingsLoader.show(); }
    Loader {
        id: settingsLoader
        active: false
        function show() {
            active = true;
            item.show();
            item.raise();
            item.requestActivate();
            root.open = false;
        }
        sourceComponent: SettingsWindow { onClosed: settingsLoader.active = false }
    }
    function toggle() {
        if (open) open = false;
        else openTab("");
    }
    function ask(text) {
        openTab("ask");
        windowHelper.grabKeyboard(true);
        askPage.compose(text);
    }
    // Opened without the cursor: close again if it does not come.
    Timer { id: graceClose; interval: 6000; onTriggered: if (!root.held) root.open = false }
    Timer { id: closeTimer; interval: settings.closeDelay; onTriggered: if (!root.held && !graceClose.running) root.open = false }
    Timer { id: openTimer; interval: Math.max(1, settings.hoverDelay); onTriggered: if (hover.hovered && !root.hidden) root.open = true }

    // ---- news that show up for a moment ----
    function showPeek(p) {
        if (open || hidden) return;
        // Something important is not replaced by something small.
        if (peek !== null && (peek.level || 0) > (p.level || 0)) return;
        peek = p;
        peekTimer.interval = settings.peekSeconds * (p.level >= 2 ? 1000 : p.level === 1 ? 560 : 250);
        peekTimer.restart();
    }
    Timer { id: peekTimer; onTriggered: if (hover.hovered) restart(); else root.peek = null }
    Connections {
        target: bridge
        function onAttention(s) {
            if (!settings.peekAgents || !settings.showAgents) return;
            var text = s.state === "done" ? s.reply.replace(/[*_`#]/g, "") : s.detail;
            root.showPeek({ agent: s.agent, state: s.state, tab: "agents", level: s.state === "done" ? 1 : 2,
                            title: Theme.agentName(s.agent) + " " + i18n.tr("peek." + s.state),
                            text: (text || s.project).replace(/\s+/g, " ") });
        }
    }
    Connections {
        target: mpris
        function onTrackChanged() {
            if (settings.peekMedia && settings.showMedia && mpris.playing)
                root.showPeek({ icon: "media", art: mpris.artUrl, tab: "media", title: mpris.title, text: mpris.artist, level: 0 });
        }
    }
    Connections {
        target: volume
        function onChangedOutside() {
            if (settings.peekVolume)
                root.showPeek({ icon: volume.muted ? "muted" : "volume", title: "", text: "", bar: volume.muted ? 0 : volume.level / 100, level: 0 });
        }
    }
    Connections {
        target: calendar
        function onReminder(e) {
            if (!settings.peekEvents || !settings.showCalendar) return;
            var t = Qt.formatTime(new Date(e.start), settings.use24h ? "HH:mm" : "h:mm AP");
            root.showPeek({ icon: "calendar", tab: "calendar", level: 2, title: e.title, text: t + (e.location && !/^https?:/.test(e.location) ? " · " + e.location.replace(/\s+/g, " ") : "") });
        }
    }
    Connections {
        target: focusTimer
        function onFinished(phase) {
            root.showPeek({ icon: phase === "focus" ? "coffee" : "focus", tab: "focus", level: 2,
                            title: i18n.tr(phase === "focus" ? "peek.focusDone" : "peek.breakDone"), text: "" });
        }
        function onNudge(word) {
            root.showPeek({ icon: "eye", tab: "focus", level: 2, title: i18n.tr("peek.nudge"),
                            text: i18n.tr("peek.nudgeText").replace("%1", word) });
        }
    }

    // ---- clock: one source, aligned to full seconds or minutes ----
    Timer {
        id: clockTimer
        onTriggered: { root.now = new Date(); schedule(); }
        function schedule() {
            var d = root.now;
            interval = settings.showSeconds ? 1000 - d.getMilliseconds() + 5
                                            : (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 5;
            restart();
        }
        Component.onCompleted: schedule()
    }
    Connections {
        target: settings
        function onValueChanged(name) {
            if (name === "showSeconds") { root.now = new Date(); clockTimer.schedule(); }
        }
    }

    // ---- tabs ----
    // No clicks needed: resting on a tab for a moment opens it. Crossing tabs right after
    // opening does not count, or the tab under the cursor would replace the default one.
    Timer { id: tabTimer; interval: 90; onTriggered: if (root.pendingTab !== "") root.tab = root.pendingTab }
    function hoverTab(id, on) {
        if (on) {
            if (Date.now() - openedAt < 400 || dragging || editing) return;
            pendingTab = id;
            tabTimer.restart();
        } else if (pendingTab === id) {
            pendingTab = "";
            tabTimer.stop();
        }
    }
    function stepTab(dir) {
        var i = tabIds.indexOf(tab);
        tab = tabIds[Math.max(0, Math.min(tabIds.length - 1, i + dir))];
    }

    function updateShape() {
        windowHelper.setShape(zone.x, island.y * ui, island.width * ui, island.height * ui, island.radius * ui,
                              Math.max(0, island.y * ui), !root.hidden, Theme.blurOn, notch);
    }

    // Contains the island and the space above it. The hover handlers sit on the parent,
    // because buttons inside would take the hover away from anything beside them.
    Item {
        id: zone
        onXChanged: root.updateShape()
        // Scaled from its top left corner
        x: settings.position === "left" ? 8 : settings.position === "right" ? root.width - width * root.ui - 8 : (root.width - width * root.ui) / 2
        transformOrigin: Item.TopLeft
        scale: root.ui
        width: island.width
        height: island.y + island.height
        HoverHandler {
            id: nearby
            enabled: !root.hidden
        }
        HoverHandler {
            id: hover
            enabled: !root.hidden
            onHoveredChanged: {
                if (hovered) {
                    graceClose.stop();
                    if (!root.open && settings.openOn === "hover") openTimer.restart();
                }
            }
        }
        TapHandler {
            enabled: !root.open && !root.hidden
            onTapped: root.open = true
        }
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: settings.showTools
            onEntered: d => {
                if (!d.hasUrls) { d.accepted = false; return; }
                root.open = true;
                root.tab = "tools";
                settings.toolsView = "files";
            }
            onDropped: d => {
                // Links to files, not the files: the source must not delete them.
                d.accept(Qt.CopyAction);
                if (settings.dropAction === "" || !actions.run(settings.dropAction, { files: windowHelper.localPaths(d.urls) }))
                    fileTray.add(d.urls);
            }
        }

        Rectangle {
            id: island
            y: root.tucked ? -1 : root.gap
            width: root.open ? root.openWidth
                 : root.peek !== null ? (root.peek.bar !== undefined ? 220 : 360)
                 : root.tucked ? 110 : Math.max(120, collapsed.implicitWidth + 30)
            height: root.open ? root.pad + root.tabBarHeight + 12 + root.contentHeight + root.pad
                  : root.peek !== null ? (root.peek.bar !== undefined ? 38 : 54) : root.tucked ? 6 : settings.islandHeight
            radius: Theme.pixel ? 0 : Math.min(Theme.radius, height / 2)
            // Attached to the edge, it grows out of it.
            topLeftRadius: root.notch ? 0 : radius
            topRightRadius: root.notch ? 0 : radius
            color: Theme.bg
            border.color: root.peek !== null && root.peek.level >= 2 ? Qt.alpha(Theme.warn, 0.6) : Theme.border
            border.width: Theme.borderWidth
            clip: true
            opacity: root.hidden ? 0 : 1
            visible: opacity > 0
            focus: true

            Behavior on y { enabled: !Theme.still; NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
            Behavior on width { enabled: !Theme.still; SpringAnimation { spring: Theme.spring; damping: Theme.damping; epsilon: 0.5 } }
            Behavior on height { enabled: !Theme.still; SpringAnimation { spring: Theme.spring; damping: Theme.damping; epsilon: 0.5 } }
            Behavior on opacity { NumberAnimation { duration: 180 } }
            onYChanged: root.updateShape()
            onWidthChanged: root.updateShape()
            onHeightChanged: root.updateShape()
            onRadiusChanged: root.updateShape()
            Component.onCompleted: root.updateShape()
            Connections {
                target: Theme
                function onBlurOnChanged() { root.updateShape(); }
            }

            Backdrop {
                anchors.fill: parent
                anchors.margins: island.border.width
                radius: Math.max(0, island.radius - island.border.width)
                topRadius: root.notch ? 0 : radius
                running: !root.hidden && !root.tucked
            }

            Keys.onEscapePressed: {
                if (homePage.editing) homePage.editing = false;
                else root.open = false;
            }
            Keys.onLeftPressed: root.stepTab(-1)
            Keys.onRightPressed: root.stepTab(1)

            // ---- closed ----
            ClosedIsland {
                id: collapsed
                anchors.centerIn: parent
                now: root.now
                moving: !root.open && !root.hidden
                opacity: root.open || root.peek !== null || root.tucked ? 0 : 1
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: root.open ? 70 : 220; easing.type: Easing.OutCubic } }
            }

            // ---- news ----
            PeekView {
                news: root.peek
                anchors.fill: parent
                opacity: root.peek !== null && !root.open ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }

            // ---- open: tabs above, page below ----
            Item {
                id: expanded
                width: root.innerWidth
                height: root.tabBarHeight + 12 + root.contentHeight
                x: Math.round((island.width - width) / 2)
                y: root.pad
                opacity: root.open ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: root.open ? 220 : 90; easing.type: Easing.OutCubic } }

                Item {
                    id: tabStrip
                    width: parent.width
                    height: root.tabBarHeight
                    ReorderRow {
                        id: tabBar
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: implicitWidth
                        height: parent.height
                        spacing: 4
                        ids: root.tabIds
                        onReordered: order => settings.tabOrder = root.mergeOrder(settings.tabOrder, order)
                        itemDelegate: Component {
                            Rectangle {
                                id: tabItem
                                property string tid: ""
                                property bool ghost: false
                                readonly property bool on: root.tab === tid
                                width: on || ghost ? tabRow.implicitWidth + 24 : 42
                                height: root.tabBarHeight
                                radius: Theme.round(height / 2)
                                color: on || ghost ? Theme.chipHover : tabHover.hovered ? Theme.chip : "transparent"
                                clip: true
                                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Row {
                                    id: tabRow
                                    anchors.centerIn: parent
                                    spacing: 7
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: tabItem.tid
                                        size: 17
                                        color: tabItem.on ? Theme.accent : Theme.dim
                                    }
                                    Text {
                                        visible: tabItem.on || tabItem.ghost
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: i18n.tr("tab." + tabItem.tid)
                                        color: Theme.text
                                        font.family: Theme.font
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                                Rectangle {
                                    visible: !tabItem.on && tabItem.tid === "agents" && bridge.waiting > 0
                                    x: parent.width - 14; y: 5
                                    width: 7; height: 7; radius: 3.5
                                    color: Theme.warn
                                }
                                HoverHandler {
                                    id: tabHover
                                    enabled: !tabItem.ghost
                                    onHoveredChanged: root.hoverTab(tabItem.tid, hovered)
                                }
                                TapHandler { enabled: !tabItem.ghost; onTapped: root.tab = tabItem.tid }
                            }
                        }
                    }
                    IconButton {
                        visible: root.tab === "home"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        icon: homePage.editing ? "check" : "pencil"
                        tint: homePage.editing ? Theme.ok : Theme.dim
                        size: 30
                        onClicked: homePage.editing = !homePage.editing
                    }
                    // Small touchpad steps add up (one notch is 120), and every change is
                    // followed by a short pause, so that one swipe is one tab.
                    WheelHandler {
                        target: null
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        property real acc: 0
                        property double lastStep: 0
                        onWheel: event => {
                            var d = Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x)
                                  ? event.angleDelta.y : event.angleDelta.x;
                            if (d === 0) return;
                            if (Date.now() - lastStep < 250) { acc = 0; return; }
                            if ((acc > 0) !== (d > 0)) acc = 0;
                            acc += d;
                            if (Math.abs(acc) < 120) return;
                            root.stepTab(acc < 0 ? 1 : -1);
                            acc = 0;
                            lastStep = Date.now();
                        }
                    }
                }

                Item {
                    id: pages
                    y: root.tabBarHeight + 12
                    width: parent.width
                    height: root.contentHeight
                    clip: true

                    component Page: Item {
                        id: pg
                        required property string pageId
                        readonly property int d: root.tabIds.indexOf(pageId) - root.tabIds.indexOf(root.tab)
                        readonly property bool shown: root.open && root.tab === pageId
                        width: pages.width; height: pages.height
                        opacity: root.tab === pageId ? 1 : 0
                        x: d === 0 ? 0 : d < 0 ? -28 : 28
                        visible: opacity > 0.01
                        enabled: root.tab === pageId
                        Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } }
                        Behavior on x { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
                    }
                    component ScrollPage: Flickable {
                        id: flick
                        anchors.fill: parent
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        Rectangle {
                            parent: flick
                            visible: flick.contentHeight > flick.height + 1
                            x: flick.width - width
                            y: flick.visibleArea.yPosition * flick.height
                            width: 3
                            height: Math.max(16, flick.visibleArea.heightRatio * flick.height)
                            radius: Theme.round(1.5)
                            color: Theme.dim
                            opacity: flick.moving ? 0.8 : 0.35
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                    }

                    Page {
                        pageId: "home"
                        ScrollPage {
                            contentHeight: homePage.implicitHeight
                            HomePage { id: homePage; now: root.now; width: pages.width; onOpenTab: id => { if (root.tabIds.indexOf(id) >= 0) root.tab = id; } }
                        }
                    }
                    Page {
                        pageId: "agents"
                        ScrollPage {
                            contentHeight: agentsPage.implicitHeight
                            AgentsPage { id: agentsPage; width: pages.width - 8 }
                        }
                    }
                    Page {
                        id: askHolder
                        pageId: "ask"
                        AskPage {
                            id: askPage
                            anchors.fill: parent
                            shown: askHolder.shown
                            // The island steps aside for the picture and comes back with it.
                            onScreenshotWanted: { root.open = false; shotTimer.restart(); }
                        }
                        Timer { id: shotTimer; interval: 450; onTriggered: assistant.takeScreenshot() }
                        Connections {
                            target: assistant
                            function onScreenshotDone() { root.openTab("ask"); }
                        }
                    }
                    Page {
                        id: mediaHolder
                        pageId: "media"
                        MediaPage { id: mediaPage; anchors.fill: parent; shown: mediaHolder.shown }
                    }
                    Page {
                        id: calendarHolder
                        pageId: "calendar"
                        CalendarPage {
                            id: calendarPage
                            now: root.now
                            anchors.fill: parent
                            shown: calendarHolder.shown
                            onSettingsWanted: { settingsPage.section = "calendar"; root.tab = "settings"; }
                        }
                    }
                    Page {
                        pageId: "tools"
                        ToolsPage { id: toolsPage; anchors.fill: parent; dropping: drop.containsDrag; onAskWanted: root.openTab("ask") }
                    }
                    Page {
                        pageId: "focus"
                        FocusPage { id: focusPage; anchors.fill: parent }
                    }
                    Page {
                        pageId: "system"
                        SystemPage { id: systemPage; width: parent.width - 8; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Page {
                        pageId: "settings"
                        ScrollPage {
                            contentHeight: settingsPage.implicitHeight + 4
                            SettingsPage { id: settingsPage; width: pages.width - 12; onWindowWanted: root.openSettings() }
                        }
                    }
                }
            }
        }
    }
}
