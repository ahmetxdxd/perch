import QtQuick

// Every session is a card. An open card shows what the agent does, what it asks, its last
// answer and a short history, and takes instructions.
Column {
    id: a
    required property var theme
    spacing: 6

    // Open card: "" = automatic (the only one, or whoever needs attention), "-" = none
    property string openKey: ""
    property double nowMs: Date.now()

    readonly property var others: agentScan.agents.filter(x => x.installed && bridge.agentIds.indexOf(x.id) < 0)

    function fmt(ms) {
        var s = Math.max(0, Math.floor(ms / 1000));
        if (s < 2) return i18n.tr("time.now");
        if (s < 60) return s + "s";
        var m = Math.floor(s / 60);
        if (m < 60) return m + "m " + ("0" + (s % 60)).slice(-2) + "s";
        return Math.floor(m / 60) + "h " + ("0" + (m % 60)).slice(-2) + "m";
    }

    Timer {
        interval: 1000
        repeat: true
        running: a.visible && bridge.count > 0
        triggeredOnStart: true
        onTriggered: a.nowMs = Date.now()
    }

    // ---- running but not connected ----
    Repeater {
        model: agentScan.agents.filter(x => x.running && x.hooks && !x.connected)
        delegate: Rectangle {
            id: band
            required property var modelData
            width: a.width; height: 40
            radius: a.theme.round(10)
            color: Qt.alpha(a.theme.warn, 0.12)
            Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "plug"; color: a.theme.warn }
            Text {
                x: 38
                width: connectBtn.x - x - 8
                anchors.verticalCenter: parent.verticalCenter
                text: band.modelData.name + " " + i18n.tr("agents.notConnected")
                color: a.theme.text
                font.family: a.theme.font
                font.pixelSize: 12
                elide: Text.ElideRight
            }
            TextButton {
                id: connectBtn
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                theme: a.theme; primary: true; tint: a.theme.warn
                text: i18n.tr("agents.connect")
                onClicked: agentScan.setHooks(band.modelData.id, true)
            }
        }
    }

    Repeater {
        model: bridge.sessions
        delegate: Item {
            id: card
            required property string agent
            required property string session
            required property string agentState
            required property string detail
            required property string project
            required property string prompt
            required property string reply
            required property double pid
            required property double since
            required property double started
            required property double tools
            required property double subagents
            required property var log
            required property var inbox
            required property var asks

            readonly property bool attention: agentState === "waiting" || agentState === "error"
            readonly property string key: agent + "/" + session
            readonly property bool expanded: {
                if (a.openKey === "-") return false;
                if (a.openKey !== "") return a.openKey === key;
                return bridge.count === 1 || attention;
            }
            readonly property var recent: log.slice(-4).reverse()
            readonly property string lastAction: {
                for (var i = log.length - 1; i >= 0; i--)
                    if (log[i].detail !== "") return log[i].detail;
                return "";
            }
            readonly property string askId: asks.length > 0 ? String(asks[0].id) : ""
            // A new question opens its card, whatever was open before.
            onAskIdChanged: if (askId !== "" && a.openKey !== "") a.openKey = key

            width: a.width
            height: 40 + (expanded ? body.implicitHeight + 10 : 0)
            clip: true
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                radius: a.theme.round(12)
                color: a.theme.chip
                border.width: card.attention ? 1 : 0
                border.color: Qt.alpha(a.theme.stateColor(card.agentState), 0.5)
            }

            // ---- header ----
            Item {
                id: head
                width: parent.width; height: 40
                AgentChar {
                    id: chr
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    theme: a.theme
                    agent: card.agent
                    agentState: card.agentState
                }
                Text {
                    id: nameT
                    x: chr.x + chr.width + 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: a.theme.agentName(card.agent)
                    color: a.theme.agentColor(card.agent)
                    font.family: a.theme.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    id: projT
                    x: nameT.x + nameT.width + 8
                    width: Math.min(implicitWidth, 130)
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.project
                    color: a.theme.dim
                    font.family: a.theme.font
                    font.pixelSize: 11
                    elide: Text.ElideMiddle
                }
                Icon {
                    id: chev
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron"; size: 14
                    color: a.theme.dim
                    rotation: card.expanded ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 160 } }
                }
                Text {
                    id: elapsed
                    anchors.right: chev.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: a.fmt(a.nowMs - card.since)
                    color: a.theme.dim
                    font.family: a.theme.font
                    font.pixelSize: 11
                    font.features: { "tnum": 1 }
                }
                Text {
                    id: stT
                    anchors.right: elapsed.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: i18n.tr("state." + card.agentState)
                    color: a.theme.stateColor(card.agentState)
                    font.family: a.theme.font
                    font.pixelSize: 12
                }
                Text {
                    x: projT.x + projT.width + 12
                    width: Math.max(0, stT.x - x - 10)
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !card.expanded
                    text: card.detail !== "" ? card.detail : card.prompt
                    textFormat: Text.PlainText
                    color: a.theme.dim
                    font.family: a.theme.font
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
                TapHandler { onTapped: a.openKey = card.expanded ? "-" : card.key }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }

            // ---- body ----
            Column {
                id: body
                x: 12; y: 40
                width: parent.width - 24
                spacing: 8
                opacity: card.expanded ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 160 } }

                // The prompt, and what is going on right now
                Text {
                    width: parent.width
                    visible: card.prompt !== ""
                    text: "› " + card.prompt
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: a.theme.dim
                    font.family: a.theme.font
                    font.pixelSize: 12
                }
                Row {
                    visible: card.asks.length === 0 && card.agentState !== "done"
                    width: parent.width
                    height: 20
                    spacing: 10
                    StateAnim {
                        id: anim
                        anchors.verticalCenter: parent.verticalCenter
                        st: card.agentState
                        col: a.theme.agentColor(card.agent)
                    }
                    Text {
                        width: parent.width - anim.width - 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.agentState === "waiting" ? (card.detail || i18n.tr("agent.terminalHint"))
                            : card.detail || card.lastAction || i18n.tr("agent.noactivity")
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        color: card.detail !== "" ? a.theme.text : a.theme.dim
                        font.family: a.theme.font
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }

                // A question from the agent
                Text {
                    visible: card.asks.length > 0 && card.asks[0].kind !== "question"
                    width: parent.width
                    text: visible ? card.asks[0].title : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: a.theme.warn
                    font.family: a.theme.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                // Rebuilt only for another question, not for every snapshot
                Loader {
                    id: askLoader
                    width: parent.width
                    active: card.askId !== ""
                    property string shown: ""
                    sourceComponent: Component {
                        AskCard {
                            property string forId: ""
                            theme: a.theme
                            ask: ({ kind: "", body: "", questions: [] })
                            more: Math.max(0, card.asks.length - 1)
                            onDecided: d => bridge.decide(card.agent, card.session, Number(forId), d)
                        }
                    }
                    function fill() {
                        if (item && card.asks.length > 0 && item.forId !== card.askId) {
                            item.picked = {};
                            item.forId = card.askId;
                            item.ask = card.asks[0];
                        }
                    }
                    onLoaded: fill()
                    Connections {
                        target: card
                        function onAskIdChanged() { askLoader.fill(); }
                    }
                }

                // Waiting in the terminal only: quick keys for agents in tmux
                Row {
                    visible: card.agentState === "waiting" && card.asks.length === 0
                    spacing: 8
                    TextButton { theme: a.theme; tint: a.theme.ok; icon: "check"; text: i18n.tr("ask.allow"); onClicked: bridge.key(card.agent, card.session, "enter") }
                    TextButton { theme: a.theme; tint: a.theme.danger; icon: "close"; text: i18n.tr("ask.deny"); onClicked: bridge.key(card.agent, card.session, "escape") }
                }

                // The agent's last answer; a click shows all of it
                Rectangle {
                    id: replyBox
                    property bool full: false
                    visible: card.reply !== "" && (card.agentState === "done" || card.agentState === "idle")
                    width: parent.width
                    height: visible ? replyText.height + 18 : 0
                    radius: a.theme.round(8)
                    color: Qt.rgba(0, 0, 0, 0.28)
                    Text {
                        id: replyText
                        x: 10; y: 9
                        width: parent.width - 20
                        height: Math.min(implicitHeight, replyBox.full ? 100000 : 68)
                        clip: true
                        text: card.reply
                        textFormat: Text.MarkdownText
                        wrapMode: Text.Wrap
                        color: a.theme.text
                        linkColor: a.theme.accent
                        font.family: a.theme.font
                        font.pixelSize: 12
                    }
                    TapHandler { onTapped: replyBox.full = !replyBox.full }
                }

                // History, newest first
                Column {
                    width: parent.width
                    visible: card.asks.length === 0 && card.recent.length > 0
                    Repeater {
                        model: card.asks.length === 0 ? card.recent : []
                        delegate: Item {
                            id: logRow
                            required property var modelData
                            required property int index
                            width: body.width; height: 19
                            opacity: 1 - index * 0.2
                            Rectangle {
                                x: 2; anchors.verticalCenter: parent.verticalCenter
                                width: 6; height: 6; radius: a.theme.round(3)
                                color: logRow.modelData.state === "tool" || logRow.modelData.state === "thinking"
                                       ? a.theme.agentColor(card.agent) : a.theme.stateColor(logRow.modelData.state)
                            }
                            Text {
                                x: 16; width: 52
                                anchors.verticalCenter: parent.verticalCenter
                                text: a.fmt(a.nowMs - logRow.modelData.t)
                                color: a.theme.dim
                                font.family: a.theme.font
                                font.pixelSize: 11
                            }
                            Text {
                                x: 70; width: parent.width - 70
                                anchors.verticalCenter: parent.verticalCenter
                                text: logRow.modelData.detail || i18n.tr("state." + logRow.modelData.state)
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                color: a.theme.text
                                font.family: a.theme.font
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // Sent instructions and what became of them
                Repeater {
                    model: card.inbox.slice(-2)
                    delegate: Item {
                        id: sent
                        required property var modelData
                        width: body.width; height: 16
                        Text {
                            width: parent.width - stat.width - 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "↳ " + sent.modelData.text
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            color: a.theme.text
                            font.family: a.theme.font
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Text {
                            id: stat
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: i18n.tr("inbox." + sent.modelData.status)
                            color: sent.modelData.status === "failed" ? a.theme.danger
                                 : sent.modelData.status === "queued" ? a.theme.warn : a.theme.ok
                            font.family: a.theme.font
                            font.pixelSize: 10
                        }
                    }
                }

                Field {
                    theme: a.theme
                    width: parent.width
                    placeholder: i18n.tr("agent.ask")
                    sendIcon: true
                    onAccepted: if (bridge.instruct(card.agent, card.session, text)) text = ""
                }

                // Footer
                Item {
                    width: parent.width; height: 26
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: [i18n.count("agent.tools", card.tools),
                               card.subagents > 0 ? i18n.count("agent.subagents", card.subagents) : "",
                               i18n.tr("agent.session").replace("%1", a.fmt(a.nowMs - card.started))].filter(x => x !== "").join("  ·  ")
                        color: a.theme.dim
                        font.family: a.theme.font
                        font.pixelSize: 11
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        IconButton {
                            visible: cursor.available && card.pid > 0
                            theme: a.theme; size: 26; iconSize: 14; icon: "terminal"; tint: a.theme.dim
                            onClicked: cursor.raiseProcess(card.pid)
                        }
                        IconButton {
                            visible: bridge.count > 1
                            theme: a.theme; size: 26; iconSize: 14; icon: "eye"; tint: a.theme.dim
                            on: bridge.focusKey === card.key
                            onClicked: bridge.focusKey = bridge.focusKey === card.key ? "" : card.key
                        }
                        IconButton {
                            theme: a.theme; size: 26; iconSize: 14; icon: "trash"; tint: a.theme.dim
                            onClicked: bridge.dismiss(card.agent, card.session)
                        }
                    }
                }
            }
        }
    }

    // ---- nothing runs ----
    Column {
        visible: bridge.count === 0
        width: a.width
        topPadding: 6
        bottomPadding: 6
        spacing: 3
        Text {
            text: bridge.connected ? i18n.tr("agents.none") : i18n.tr("agents.nodaemon")
            color: a.theme.text
            font.family: a.theme.font
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: i18n.tr("agents.hint")
            color: a.theme.dim
            font.family: a.theme.font
            font.pixelSize: 12
        }
    }

    // ---- other agents on this computer ----
    Text {
        visible: a.others.length > 0
        topPadding: 6
        text: i18n.tr("agents.installed")
        color: a.theme.dim
        font.family: a.theme.font
        font.pixelSize: 11
    }
    Flow {
        width: a.width
        spacing: 6
        Repeater {
            model: a.others
            delegate: Rectangle {
                id: inst
                required property var modelData
                width: instRow.implicitWidth + 24; height: 32
                radius: a.theme.round(10)
                color: a.theme.chip
                Row {
                    id: instRow
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    AgentChar {
                        anchors.verticalCenter: parent.verticalCenter
                        theme: a.theme
                        agent: inst.modelData.id
                        agentState: "idle"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: inst.modelData.name
                        color: a.theme.text
                        font.family: a.theme.font
                        font.pixelSize: 12
                    }
                    Rectangle {
                        visible: inst.modelData.running || inst.modelData.connected
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6; height: 6; radius: 3
                        color: inst.modelData.running ? a.theme.ok : a.theme.dim
                    }
                }
            }
        }
    }
}
