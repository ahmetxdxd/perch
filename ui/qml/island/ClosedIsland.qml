import QtQuick

// What the island shows while it is closed: the parts the user chose, in their order.
Row {
    id: c
    required property date now
    property bool moving: true
    spacing: settings.islandSpacing

    readonly property var nextEvent: {
        var t = c.now.getTime(), list = calendar.upcoming.filter(e => !e.allDay && e.end > t);
        return list.length > 0 && list[0].start - t < 12 * 3600000 ? list[0] : null;
    }
    function partVisible(id) {
        if (settings.islandHidden.indexOf(id) >= 0) return false;
        switch (id) {
        case "date": return true;
        case "event": return settings.showCalendar && nextEvent !== null;
        case "lyrics": return settings.showMedia && settings.lyrics && mpris.playing && lyrics.status === "ok";
        case "agents": return settings.showAgents;
        case "clock": return settings.showClock;
        case "focus": return focusTimer.running;
        case "media": return settings.showMedia && mpris.playing;
        case "weather": return settings.showWeather && weather.ok;
        case "battery": return settings.showBattery && battery.present;
        case "actions": return actions.running > 0;
        case "system": return settings.systemInIsland && (settings.sysCpu || settings.sysRam || settings.sysDisk || settings.sysNet || settings.sysTemp);
        }
        return false;
    }
    readonly property var parts: ({ agents: partAgents, clock: partClock, date: partDate, event: partEvent, focus: partFocus, media: partMedia, lyrics: partLyrics,
                                          weather: partWeather, battery: partBattery, system: partSystem, actions: partActions })
    Component {
        id: partAgents
        Row {
            spacing: 7
            Repeater {
                model: bridge.sessions
                delegate: AgentChar {
                    required property string session
                    anchors.verticalCenter: parent.verticalCenter
                    visible: bridge.focusKey === "" || bridge.focusKey === agent + "/" + session
                             || agentState === "waiting" || agentState === "error"
                }
            }
            // Somebody is always home.
            AgentChar { anchors.verticalCenter: parent.verticalCenter; visible: bridge.count === 0; agent: ""; agentState: "idle" }
            // What matters most right now. Fixed width, so that the island stays calm.
            Text {
                readonly property var h: bridge.headline
                visible: h.state !== undefined
                anchors.verticalCenter: parent.verticalCenter
                width: visible ? 150 : 0
                leftPadding: 3
                text: h.state === undefined ? "" : h.detail || i18n.tr("state." + h.state)
                textFormat: Text.PlainText
                maximumLineCount: 1
                color: h.state === "waiting" || h.state === "error" ? Theme.stateColor(h.state) : Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }
    Component { id: partClock; ClockWidget { now: c.now } }
    Component {
        id: partFocus
        Row {
            spacing: 4
            Icon { anchors.verticalCenter: parent.verticalCenter; name: focusTimer.phase === "break" ? "coffee" : "focus"; size: 13; color: focusTimer.phase === "break" ? Theme.ok : Theme.accent }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.duration(focusTimer.remaining)
                color: focusTimer.paused ? Theme.dim : Theme.text
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }
    }
    Component {
        id: partMedia
        Row {
            spacing: 7
            CoverArt { visible: settings.mediaPart !== "bars"; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; style: settings.coverStyle === "square" ? "square" : "circle" }
            EqBars { visible: settings.mediaPart !== "cover"; anchors.verticalCenter: parent.verticalCenter; barColor: Theme.accent; active: c.moving && !Theme.still && mpris.playing }
        }
    }
    Component { id: partLyrics; LyricLine { pixelSize: 13; width: implicitWidth; Behavior on width { enabled: !Theme.still; NumberAnimation { duration: Theme.ms(260); easing.type: Easing.OutCubic } } } }
    Component { id: partDate; Text { text: c.now.toLocaleDateString(Qt.locale("en_GB"), "ddd d"); color: Theme.dim; font.family: Theme.font; font.pixelSize: 12 } }
    Component {
        id: partEvent
        Row {
            id: evPart
            readonly property var e: c.nextEvent || ({ title: "", start: 0, color: "" })
            readonly property int minutes: Math.ceil((e.start - c.now.getTime()) / 60000)
            spacing: 6
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: Theme.round(3); color: evPart.e.color || Theme.accent }
            Text { anchors.verticalCenter: parent.verticalCenter; text: evPart.e.title; textFormat: Text.PlainText; width: Math.min(implicitWidth, 110); elide: Text.ElideRight; color: Theme.text; font.family: Theme.font; font.pixelSize: 12 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: evPart.minutes <= 0 ? i18n.tr("cal.now") : evPart.minutes < 60 ? evPart.minutes + "m" : Qt.formatTime(new Date(evPart.e.start), settings.use24h ? "HH:mm" : "h:mm AP")
                color: evPart.minutes <= 10 ? Theme.warn : Theme.dim
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }
    Component { id: partWeather; WeatherWidget { compact: true } }
    Component {
        id: partBattery
        Row {
            spacing: 3
            Icon { anchors.verticalCenter: parent.verticalCenter; name: battery.charging ? "bolt" : "battery"; size: 14; color: !battery.charging && battery.percent <= 15 ? Theme.danger : battery.charging ? Theme.ok : Theme.dim }
            Text { anchors.verticalCenter: parent.verticalCenter; text: battery.percent + "%"; color: Theme.text; font.family: Theme.font; font.pixelSize: 11 }
        }
    }
    Component {
        id: partActions
        Row {
            spacing: 5
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "bolt"; size: 13; color: Theme.accent }
            Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 150); elide: Text.ElideRight; text: actions.progress; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 12 }
        }
    }
    Component { id: partSystem; SystemSummary { compact: true } }

    Repeater {
        model: settings.islandOrder
        delegate: Loader {
            required property string modelData
            anchors.verticalCenter: parent.verticalCenter
            active: c.partVisible(modelData)
            visible: active
            sourceComponent: c.parts[modelData]
        }
    }
}
