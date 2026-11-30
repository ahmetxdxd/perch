import QtQuick

// One widget of the home page: "small" is one cell, "wide" two, "large" two by two.
Rectangle {
    id: w
    required property var theme
    required property date now
    required property string wid
    property string size: "small"
    property var limitRows: []
    signal openTab(string id)
    readonly property bool small: size === "small"
    readonly property bool large: size === "large"
    // Widgets that lead somewhere react to the cursor.
    readonly property string leads: ({ event: "calendar", month: "calendar", media: "media", lyrics: "media", agents: "agents", limits: "agents",
                                       focus: "focus", system: "system", note: "tools", clipboard: "tools", files: "tools", clock: "", date: "calendar" })[wid] || ""
    radius: theme.round(12)
    color: hov.hovered && leads !== "" ? theme.chipHover : theme.chip
    Behavior on color { ColorAnimation { duration: 120 } }
    clip: true

    HoverHandler { id: hov; cursorShape: w.leads !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler {
        enabled: w.leads !== ""
        onTapped: {
            if (w.wid === "note") settings.toolsView = "notes";
            else if (w.wid === "clipboard") settings.toolsView = "clipboard";
            else if (w.wid === "files") settings.toolsView = "files";
            w.openTab(w.leads);
        }
    }

    component T: Text {
        color: w.theme.text
        font.family: w.theme.font
        font.pixelSize: 12
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Dim: T { color: w.theme.dim; font.pixelSize: 11 }

    function deg(c) { return Math.round(settings.fahrenheit ? c * 9 / 5 + 32 : c) + "°"; }
    function until(sec) {
        var m = Math.max(0, Math.round((sec * 1000 - now.getTime()) / 60000));
        return m < 60 ? m + "m" : m < 1440 ? Math.floor(m / 60) + "h " + (m % 60) + "m" : Math.round(m / 1440) + "d";
    }
    function when(e) {
        var d = new Date(e.start), t = now, days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(t.getFullYear(), t.getMonth(), t.getDate())) / 86400000);
        var day = days <= 0 ? i18n.tr("cal.today") : days === 1 ? i18n.tr("cal.tomorrow") : d.toLocaleDateString(Qt.locale("en_GB"), "ddd d MMM");
        if (e.allDay) return day;
        var left = Math.round((e.start - t.getTime()) / 60000);
        if (e.start <= t.getTime()) return i18n.tr("cal.now");
        if (left < 60) return i18n.tr("cal.in").replace("%1", left + " min");
        return day + ", " + Qt.formatTime(d, settings.use24h ? "HH:mm" : "h:mm AP");
    }

    Loader {
        anchors.fill: parent
        sourceComponent: ({ clock: cClock, date: cDate, weather: cWeather, event: cEvent, month: cMonth, media: cMedia, lyrics: cLyrics,
                            volume: cVolume, wifi: cRadio, bluetooth: cRadio, limits: cLimits, agents: cAgents, focus: cFocus, battery: cBattery,
                            system: cSystem, note: cNote, links: cLinks, clipboard: cClipboard, files: cFiles, actions: cActions, world: cWorld, mascot: cMascot })[w.wid]
    }

    Component {
        id: cClock
        Item {
            Column {
                anchors.centerIn: w.small ? parent : undefined
                anchors.verticalCenter: parent.verticalCenter
                x: 16
                width: w.small ? implicitWidth : parent.width - 32
                spacing: w.large ? 10 : 2
                ClockWidget {
                    theme: w.theme; now: w.now; big: true
                    size: w.small ? 25 : w.large ? (settings.clockStyle === "analog" ? 64 : settings.showSeconds ? 46 : 60)
                        : settings.clockStyle === "stacked" ? 30 : settings.clockStyle === "analog" ? 36 : 36
                }
                Dim {
                    visible: !w.small && (settings.clockStyle === "digital" || settings.clockStyle === "thin" || w.large)
                    width: parent.width
                    font.pixelSize: 13
                    text: w.now.toLocaleDateString(Qt.locale("en_GB"), settings.dateFormat)
                }
            }
        }
    }
    Component {
        id: cDate
        Item {
            Column {
                anchors.centerIn: parent
                Dim { anchors.horizontalCenter: parent.horizontalCenter; color: w.theme.accent; text: w.now.toLocaleDateString(Qt.locale("en_GB"), "ddd") ; font.weight: Font.DemiBold }
                T { anchors.horizontalCenter: parent.horizontalCenter; text: w.now.getDate(); font.pixelSize: 28; font.weight: Font.DemiBold }
                Dim { anchors.horizontalCenter: parent.horizontalCenter; text: w.now.toLocaleDateString(Qt.locale("en_GB"), "MMMM") }
            }
        }
    }
    Component {
        id: cWeather
        Item {
            Column {
                visible: w.small
                anchors.centerIn: parent
                T { anchors.horizontalCenter: parent.horizontalCenter; text: weather.icon; font.pixelSize: 22 }
                T { anchors.horizontalCenter: parent.horizontalCenter; text: weather.ok ? w.deg(weather.tempC) : "–"; font.pixelSize: 18; font.weight: Font.DemiBold }
            }
            WeatherWidget { visible: !w.small && weather.ok; theme: w.theme; x: 14; y: w.large ? 18 : 8 }
            Dim { visible: !weather.ok && !w.small; anchors.centerIn: parent; text: i18n.tr("home.noCity") }
            Row {
                visible: !w.small && weather.ok
                anchors.horizontalCenter: parent.horizontalCenter
                y: w.large ? 88 : 46
                spacing: w.large ? 22 : 20
                Repeater {
                    model: weather.hours
                    delegate: Column {
                        id: hour
                        required property var modelData
                        spacing: w.large ? 4 : 0
                        Dim { visible: w.large; anchors.horizontalCenter: parent.horizontalCenter; text: ("0" + hour.modelData.hour).slice(-2) + ":00"; font.pixelSize: 10 }
                        Row {
                            visible: !w.large
                            spacing: 3
                            T { text: hour.modelData.icon; font.pixelSize: 11 }
                            T { text: w.deg(hour.modelData.tempC); font.pixelSize: 11 }
                        }
                        T { visible: w.large; anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.icon; font.pixelSize: 18 }
                        T { visible: w.large; anchors.horizontalCenter: parent.horizontalCenter; text: w.deg(hour.modelData.tempC) }
                        Dim { visible: !w.large; anchors.horizontalCenter: parent.horizontalCenter; text: ("0" + hour.modelData.hour).slice(-2) + ":00"; font.pixelSize: 9 }
                    }
                }
            }
        }
    }
    Component {
        id: cEvent
        Item {
            readonly property var list: calendar.upcoming.filter(e => e.end > w.now.getTime()).slice(0, w.large ? 4 : 1)
            Column {
                visible: parent.list.length > 0
                x: 14
                width: parent.width - 28
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                Repeater {
                    model: parent.parent.list
                    delegate: Item {
                        id: evRow
                        required property var modelData
                        width: parent.width
                        height: 34
                        Rectangle { width: 3; height: parent.height; radius: w.theme.round(1.5); color: evRow.modelData.color || w.theme.accent }
                        T { x: 12; width: parent.width - 12 - (join.visible ? 36 : 0); text: evRow.modelData.title; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Dim { x: 12; y: 18; width: parent.width - 12 - (join.visible ? 36 : 0); text: w.when(evRow.modelData) + (evRow.modelData.location && !/^https?:/.test(evRow.modelData.location) ? " · " + evRow.modelData.location.replace(/\s+/g, " ") : "") }
                        IconButton { id: join; visible: evRow.modelData.link !== ""; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; theme: w.theme; icon: "link"; tint: w.theme.accent; onClicked: Qt.openUrlExternally(evRow.modelData.link) }
                    }
                }
            }
            Row {
                visible: parent.list.length === 0
                anchors.centerIn: parent
                spacing: 8
                Icon { anchors.verticalCenter: parent.verticalCenter; name: "calendar"; size: 18; color: w.theme.dim }
                Dim { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("cal.nothing") }
            }
        }
    }
    Component {
        id: cMonth
        Item {
            T { x: 12; y: 8; text: w.now.toLocaleDateString(Qt.locale("en_GB"), "MMMM"); font.weight: Font.DemiBold }
            MonthGrid { x: 8; y: 28; width: parent.width - 16; height: parent.height - 34; theme: w.theme; now: w.now; small: true; enabled: false }
        }
    }
    Component {
        id: cMedia
        Item {
            id: med
            readonly property bool has: mpris.available && mpris.title !== ""
            Row {
                visible: !med.has
                anchors.centerIn: parent
                spacing: 8
                Icon { anchors.verticalCenter: parent.verticalCenter; name: "media"; size: 18; color: w.theme.dim }
                Dim { anchors.verticalCenter: parent.verticalCenter; text: i18n.tr("media.none") }
            }
            CoverArt {
                id: art
                visible: med.has
                theme: w.theme
                x: w.large ? (parent.width - width) / 2 : 10
                y: w.large ? 10 : 10
                width: w.large ? 84 : 64; height: width
            }
            Column {
                visible: med.has
                x: w.large ? 12 : 84
                y: w.large ? 98 : 9
                width: parent.width - x - 10
                T { width: parent.width; text: mpris.title; font.weight: Font.DemiBold; horizontalAlignment: w.large ? Text.AlignHCenter : Text.AlignLeft }
                Dim { width: parent.width; text: mpris.artist || mpris.player; horizontalAlignment: w.large ? Text.AlignHCenter : Text.AlignLeft }
                Row {
                    x: w.large ? (parent.width - width) / 2 : -6
                    spacing: w.large ? 10 : 2
                    IconButton { theme: w.theme; icon: "previous"; enabled: mpris.canPrevious; onClicked: mpris.previous() }
                    IconButton { theme: w.theme; icon: mpris.playing ? "pause" : "play"; size: 30; iconSize: 17; tint: w.theme.accent; onClicked: mpris.playPause() }
                    IconButton { theme: w.theme; icon: "next"; enabled: mpris.canNext; onClicked: mpris.next() }
                }
            }
        }
    }
    Component {
        id: cLyrics
        Item {
            LyricsView { visible: w.large && settings.lyrics; anchors.fill: parent; anchors.margins: 10; theme: w.theme; shown: visible }
            LyricLine { visible: !w.large && settings.lyrics && lyrics.status === "ok"; x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter; theme: w.theme; pixelSize: 15; centered: true }
            Dim {
                visible: !settings.lyrics || (!w.large && lyrics.status !== "ok")
                anchors.centerIn: parent
                width: parent.width - 24
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: i18n.tr(!settings.lyrics ? "lyrics.off" : mpris.title === "" ? "media.none" : "lyrics." + (lyrics.status || "none"))
            }
        }
    }
    Component {
        id: cVolume
        Item {
            IconButton { id: mute; x: 10; anchors.verticalCenter: parent.verticalCenter; theme: w.theme; size: 34; iconSize: 18; icon: volume.muted ? "muted" : "volume"; tint: volume.muted ? w.theme.dim : w.theme.text; onClicked: volume.toggleMute() }
            Slider { x: 52; width: parent.width - x - 50; anchors.verticalCenter: parent.verticalCenter; theme: w.theme; thick: true; tint: volume.muted ? w.theme.dim : w.theme.accent; value: volume.level / 100; onMoved: v => volume.level = Math.round(v * 100) }
            Dim { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: volume.level; font.features: { "tnum": 1 } }
        }
    }
    Component {
        id: cRadio
        Item {
            readonly property bool wifi: w.wid === "wifi"
            readonly property bool on: wifi ? radios.wifi : radios.bluetooth
            Rectangle {
                id: dot
                x: w.small ? (parent.width - width) / 2 : 12
                y: w.small ? 10 : (parent.height - height) / 2
                width: 34; height: 34
                radius: w.theme.round(17)
                color: parent.on ? w.theme.accent : w.theme.chip
                Behavior on color { ColorAnimation { duration: 150 } }
                Icon { anchors.centerIn: parent; name: w.wid; size: 18; color: dot.parent.on ? w.theme.accentText : w.theme.dim }
            }
            Column {
                x: w.small ? 6 : 58
                y: w.small ? 48 : (parent.height - height) / 2
                width: parent.width - x - 6
                T { width: parent.width; horizontalAlignment: w.small ? Text.AlignHCenter : Text.AlignLeft; text: i18n.tr("home." + w.wid); font.weight: Font.DemiBold }
                Dim {
                    width: parent.width
                    visible: !w.small || text !== ""
                    horizontalAlignment: w.small ? Text.AlignHCenter : Text.AlignLeft
                    text: !dot.parent.on ? i18n.tr("home.off") : (dot.parent.wifi ? radios.network : radios.device) || i18n.tr("home.on")
                }
            }
            // The round sign switches; the rest opens the desktop's own page.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => {
                    if (m.button === Qt.LeftButton && (w.small ? m.y < 46 : m.x < 52)) dot.parent.wifi ? radios.toggleWifi() : radios.toggleBluetooth();
                    else radios.openSettings(w.wid);
                }
            }
        }
    }
    Component {
        id: cLimits
        Item {
            id: lims
            readonly property var claude: bridge.usage.claude || ({})
            Dim { visible: w.limitRows.length === 0; anchors.centerIn: parent; text: i18n.tr("home.limits") }
            Column {
                x: 14
                width: parent.width - 28
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Repeater {
                    model: w.limitRows
                    delegate: Item {
                        id: lim
                        required property string modelData
                        readonly property var u: lims.claude[modelData] || ({ used: 0, resets: 0 })
                        width: parent.width; height: 24
                        Dim { text: i18n.tr("home." + lim.modelData) }
                        T { anchors.right: parent.right; font.pixelSize: 11; font.features: { "tnum": 1 }; text: Math.round(lim.u.used) + "% · " + w.until(lim.u.resets) }
                        Rectangle {
                            y: 17
                            width: parent.width; height: 5
                            radius: w.theme.round(2.5)
                            color: w.theme.chip
                            Rectangle { width: parent.width * Math.min(1, lim.u.used / 100); height: parent.height; radius: parent.radius; color: lim.u.used >= 85 ? w.theme.danger : lim.u.used >= 60 ? w.theme.warn : w.theme.accent }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: cAgents
        Item {
            Dim { visible: bridge.count === 0; anchors.centerIn: parent; text: i18n.tr("agents.none") }
            Column {
                x: 14; y: 11
                width: parent.width - 28
                spacing: 10
                Repeater {
                    model: bridge.sessions
                    delegate: Item {
                        id: ag
                        required property string agent
                        required property string agentState
                        required property string detail
                        required property string project
                        width: parent.width; height: 26
                        AgentChar { anchors.verticalCenter: parent.verticalCenter; theme: w.theme; agent: ag.agent; agentState: ag.agentState }
                        T { x: 34; width: parent.width - 34; text: ag.project || w.theme.agentName(ag.agent); font.weight: Font.DemiBold }
                        Dim { x: 34; y: 14; width: parent.width - 34; text: ag.detail || i18n.tr("state." + ag.agentState); maximumLineCount: 1; color: ag.agentState === "waiting" || ag.agentState === "error" ? w.theme.stateColor(ag.agentState) : w.theme.dim }
                    }
                }
            }
        }
    }
    Component {
        id: cFocus
        Item {
            readonly property bool run: focusTimer.running
            Column {
                anchors.centerIn: w.small ? parent : undefined
                anchors.verticalCenter: parent.verticalCenter
                x: 14
                T { id: left; anchors.horizontalCenter: w.small ? parent.horizontalCenter : undefined; readonly property int sec: run ? focusTimer.remaining : settings.focusMinutes * 60; text: Math.floor(sec / 60) + ":" + ("0" + sec % 60).slice(-2); font.pixelSize: 24; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                Dim { anchors.horizontalCenter: w.small ? parent.horizontalCenter : undefined; text: run ? i18n.tr("focus." + focusTimer.phase) : i18n.tr("tab.focus") }
            }
            Row {
                visible: !w.small
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                IconButton { theme: w.theme; size: 36; filled: true; icon: !run || focusTimer.paused ? "play" : "pause"; tint: w.theme.accent; onClicked: run ? focusTimer.pause() : focusTimer.startFocus(settings.focusMinutes) }
                IconButton { visible: run; theme: w.theme; size: 36; filled: true; icon: "stop"; onClicked: focusTimer.stop() }
            }
            Rectangle { visible: run; anchors.bottom: parent.bottom; height: 3; width: parent.width * (1 - focusTimer.progress); color: focusTimer.phase === "break" ? w.theme.ok : w.theme.accent }
        }
    }
    Component {
        id: cBattery
        Item {
            Column {
                anchors.centerIn: parent
                spacing: 4
                Icon { anchors.horizontalCenter: parent.horizontalCenter; name: battery.charging ? "bolt" : "battery"; size: 24; color: battery.charging ? w.theme.ok : battery.percent <= 15 ? w.theme.danger : w.theme.text }
                T { anchors.horizontalCenter: parent.horizontalCenter; text: battery.present ? battery.percent + "%" : "–"; font.pixelSize: 16; font.weight: Font.DemiBold }
            }
        }
    }
    Component {
        id: cSystem
        Item {
            Row {
                anchors.centerIn: parent
                spacing: w.small ? 10 : 22
                Repeater {
                    model: w.small ? [["CPU", sysinfo.cpu], ["RAM", sysinfo.ramPercent]] : [["CPU", sysinfo.cpu], ["RAM", sysinfo.ramPercent], [i18n.tr("sys.disk"), sysinfo.diskPercent]]
                    delegate: Column {
                        id: bar
                        required property var modelData
                        spacing: 4
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 12; height: 34
                            radius: w.theme.round(6)
                            color: w.theme.chip
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Math.max(4, parent.height * bar.modelData[1] / 100); radius: parent.radius; color: bar.modelData[1] >= 85 ? w.theme.danger : w.theme.accent }
                        }
                        Dim { anchors.horizontalCenter: parent.horizontalCenter; text: w.small ? bar.modelData[0] : bar.modelData[0] + " " + Math.round(bar.modelData[1]) + "%"; font.pixelSize: 10 }
                    }
                }
            }
        }
    }
    Component {
        id: cNote
        Item {
            Icon { x: 12; y: 12; name: "note"; size: 14; color: w.theme.accent }
            Text {
                x: 34; y: 10
                width: parent.width - 46
                height: parent.height - 20
                text: notes.text || i18n.tr("tools.notePlaceholder")
                color: notes.text ? w.theme.text : w.theme.dim
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                font.family: w.theme.font
                font.pixelSize: 12
            }
        }
    }
    Component {
        id: cLinks
        Item {
            Flow {
                x: 10; y: 10
                width: parent.width - 20
                height: parent.height - 14
                clip: true
                spacing: 6
                Repeater {
                    model: settings.links
                    delegate: TextButton {
                        required property string modelData
                        theme: w.theme
                        icon: "link"
                        text: modelData.split("|")[0]
                        onClicked: Qt.openUrlExternally(modelData.split("|").slice(1).join("|"))
                    }
                }
            }
        }
    }
    Component {
        id: cActions
        Item {
            Dim { visible: actions.list.length === 0; anchors.centerIn: parent; text: i18n.tr("home.noActions") }
            Flow {
                x: 10; y: 10
                width: parent.width - 20
                height: parent.height - 14
                clip: true
                spacing: 6
                Repeater {
                    model: actions.list.filter(a => ["manual", "text", "daily"].indexOf(a.when) >= 0)
                    delegate: TextButton {
                        required property var modelData
                        theme: w.theme
                        icon: modelData.icon
                        text: modelData.name
                        onClicked: actions.run(modelData.id, modelData.when === "text" ? { text: clipboard.items[0] || "" } : {})
                    }
                }
            }
        }
    }
    Component {
        id: cClipboard
        Item {
            Dim { visible: clipboard.items.length === 0; anchors.centerIn: parent; text: i18n.tr(settings.clipboardHistory ? "tools.clipEmpty" : "tools.clipOff") }
            Column {
                x: 8; y: 8
                width: parent.width - 16
                spacing: 4
                Repeater {
                    model: clipboard.items.slice(0, w.large ? 5 : 2)
                    delegate: Rectangle {
                        id: clipRow
                        required property string modelData
                        width: parent.width; height: 31
                        radius: w.theme.round(8)
                        color: clipMa.containsMouse ? w.theme.chipHover : "transparent"
                        T { x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; text: clipRow.modelData.slice(0, 200).replace(/\s+/g, " ").trim(); maximumLineCount: 1 }
                        MouseArea { id: clipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: clipboard.copy(clipRow.modelData) }
                    }
                }
            }
        }
    }
    Component {
        id: cFiles
        Item {
            Column {
                anchors.centerIn: parent
                spacing: 4
                Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "tools"; size: 24; color: fileTray.files.length > 0 ? w.theme.accent : w.theme.dim }
                Dim { anchors.horizontalCenter: parent.horizontalCenter; text: fileTray.files.length > 0 ? i18n.count("home.files", fileTray.files.length) : i18n.tr("tools.files") }
            }
        }
    }
    Component {
        id: cWorld
        Item {
            Dim { visible: settings.zones.length === 0; anchors.centerIn: parent; text: i18n.tr("home.noZones") }
            Grid {
                anchors.centerIn: parent
                columns: w.large ? 2 : 3
                columnSpacing: 26
                rowSpacing: 8
                horizontalItemAlignment: Grid.AlignHCenter
                Repeater {
                    model: settings.zones.slice(0, w.large ? 8 : 3)
                    delegate: Column {
                        required property string modelData
                        T { anchors.horizontalCenter: parent.horizontalCenter; text: calendar.zoneTime(modelData, w.now.getTime(), settings.use24h); font.pixelSize: 16; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                        Dim { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.split("/").pop().replace(/_/g, " ") }
                    }
                }
            }
        }
    }
    Component {
        id: cMascot
        Item {
            AgentChar {
                id: pet
                anchors.centerIn: parent
                anchors.verticalCenterOffset: w.large ? -6 : 6
                scale: w.large ? 3.6 : 2
                theme: w.theme
                agent: ""
                agentState: "idle"
            }
            Dim {
                visible: w.large
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - 30
                text: i18n.tr(w.now.getHours() < 5 ? "hi.night" : w.now.getHours() < 12 ? "hi.morning" : w.now.getHours() < 18 ? "hi.day" : "hi.evening")
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pet.wake() }
        }
    }
}
