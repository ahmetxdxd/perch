import QtQuick

// News that show up in the closed island for a moment.
Item {
    id: peekView
    property var news: null             // { icon | agent | art, state, title, text, bar }
    // Keeps the last news while fading out
    property var p: ({ title: "", text: "" })
    onNewsChanged: if (news !== null) p = news

    AgentChar {
        visible: peekView.p.agent !== undefined
        x: 22
        anchors.verticalCenter: parent.verticalCenter
        scale: 1.35
        agent: peekView.p.agent || ""
        agentState: peekView.p.state || ""
    }
    Rectangle {
        visible: peekView.p.art !== undefined
        x: 9
        anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 36
        radius: Theme.round(8)
        color: Theme.chip
        clip: true
        Image { id: peekArt; anchors.fill: parent; source: peekView.p.art || ""; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(72, 72); asynchronous: true }
    }
    Icon {
        visible: peekView.p.icon !== undefined && peekArt.status !== Image.Ready
        x: peekView.p.bar !== undefined ? 16 : 19
        anchors.verticalCenter: parent.verticalCenter
        name: peekView.p.icon || ""
        size: 18
        color: Theme.accent
    }
    Slider {
        visible: peekView.p.bar !== undefined
        x: 46
        width: parent.width - x - 20
        anchors.verticalCenter: parent.verticalCenter
        thick: true
        enabled: false
        value: peekView.p.bar || 0
    }
    Column {
        visible: peekView.p.bar === undefined
        x: 64
        width: parent.width - x - 20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Text { width: parent.width; text: peekView.p.title; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight }
        Text { width: parent.width; visible: text !== ""; text: peekView.p.text; textFormat: Text.PlainText; maximumLineCount: 1; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight }
    }
}
