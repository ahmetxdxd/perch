import QtQuick

// What is playing, with its controls and optional lyrics.
Item {
    id: m
    required property var theme
    readonly property bool has: mpris.available && mpris.title !== ""
    readonly property bool words: has && settings.lyrics
    readonly property int line: { var _ = mpris.positionSec; return words && lyrics.status === "ok" ? lyrics.lineAt(mpris.positionSec) : -1; }
    implicitHeight: has ? 136 + (words ? 92 : 0) : 120

    function fmt(sec) {
        if (!(sec > 0)) return "0:00";
        var s = Math.floor(sec % 60);
        return Math.floor(sec / 60) + ":" + (s < 10 ? "0" : "") + s;
    }

    Text {
        visible: !m.has
        anchors.centerIn: parent
        text: i18n.tr("media.none")
        color: m.theme.dim
        font.family: m.theme.font
        font.pixelSize: 13
    }

    Rectangle {
        id: cover
        visible: m.has
        width: 128; height: 128
        y: 4
        radius: m.theme.round(14)
        color: m.theme.chip
        clip: true
        Image {
            id: art
            anchors.fill: parent
            source: m.has ? mpris.artUrl : ""
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: !m.theme.pixel
        }
        Icon { anchors.centerIn: parent; visible: art.status !== Image.Ready; name: "media"; size: 40; color: m.theme.dim }
    }
    Column {
        visible: m.has
        x: 148
        y: 6
        width: parent.width - x
        spacing: 3
        Text {
            width: parent.width
            text: mpris.title
            textFormat: Text.PlainText
            color: m.theme.text
            font.family: m.theme.font
            font.pixelSize: 16
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: [mpris.artist, mpris.album].filter(x => x !== "").join(" — ") || mpris.player
            textFormat: Text.PlainText
            color: m.theme.dim
            font.family: m.theme.font
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        Item { width: 1; height: 5 }
        Slider {
            visible: mpris.lengthSec > 0
            width: parent.width
            theme: m.theme
            enabled: mpris.canSeek
            value: mpris.progress
            onMoved: v => mpris.seekTo(v)
        }
        Item {
            visible: mpris.lengthSec > 0
            width: parent.width; height: 13
            Text {
                text: m.fmt(mpris.positionSec)
                color: m.theme.dim; font.family: m.theme.font; font.pixelSize: 10
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.right: parent.right
                text: m.fmt(mpris.lengthSec)
                color: m.theme.dim; font.family: m.theme.font; font.pixelSize: 10
                font.features: { "tnum": 1 }
            }
        }
        Item {
            width: parent.width; height: 40
            Row {
                anchors.centerIn: parent
                spacing: 12
                IconButton { theme: m.theme; size: 36; icon: "previous"; iconSize: 18; enabled: mpris.canPrevious; onClicked: mpris.previous() }
                IconButton { theme: m.theme; size: 40; icon: mpris.playing ? "pause" : "play"; iconSize: 20; filled: true; enabled: mpris.canControl; onClicked: mpris.playPause() }
                IconButton { theme: m.theme; size: 36; icon: "next"; iconSize: 18; enabled: mpris.canNext; onClicked: mpris.next() }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                IconButton { theme: m.theme; visible: mpris.hasShuffle; icon: "shuffle"; tint: mpris.shuffle ? m.theme.accent : m.theme.dim; onClicked: mpris.toggleShuffle() }
                IconButton {
                    theme: m.theme; visible: mpris.hasLoop; icon: "repeat"
                    tint: mpris.loop !== "None" ? m.theme.accent : m.theme.dim
                    onClicked: mpris.cycleLoop()
                    Text { visible: mpris.loop === "Track"; anchors.right: parent.right; text: "1"; color: m.theme.accent; font.pixelSize: 9; font.bold: true }
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                theme: m.theme; icon: "lyrics"
                tint: settings.lyrics ? m.theme.accent : m.theme.dim
                onClicked: settings.lyrics = !settings.lyrics
            }
        }
    }

    // ---- lyrics ----
    Column {
        visible: m.words
        y: 146
        width: parent.width
        spacing: 4
        Repeater {
            model: m.words ? 3 : 0
            delegate: Text {
                id: lyric
                required property int index
                readonly property int at: m.line + index - 1
                width: m.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: lyrics.status === "ok" ? (at >= 0 && at < lyrics.lines.length ? lyrics.lines[at].text || "♪" : "")
                    : index === 1 ? i18n.tr("lyrics." + (lyrics.status || "none")) : ""
                color: index === 1 && lyrics.status === "ok" ? m.theme.text : m.theme.dim
                opacity: index === 1 ? 1 : 0.6
                font.family: m.theme.font
                font.pixelSize: index === 1 ? 15 : 12
                font.weight: index === 1 ? Font.DemiBold : Font.Normal
            }
        }
    }
}
