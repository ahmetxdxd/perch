import QtQuick

// What is playing, with its controls and optional lyrics.
Item {
    id: m
    readonly property bool has: mpris.available && mpris.title !== ""
    property bool shown: false
    readonly property bool words: has && settings.lyrics
    implicitHeight: has ? 136 + (words ? 210 : 44) : 120

    function fmt(sec) {
        if (!(sec > 0)) return "0:00";
        var s = Math.floor(sec % 60);
        return Math.floor(sec / 60) + ":" + (s < 10 ? "0" : "") + s;
    }

    Text {
        visible: !m.has
        anchors.centerIn: parent
        text: i18n.tr("media.none")
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 13
    }

    CoverArt {
        visible: m.has
        width: 128; height: 128
        y: 4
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
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 16
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: [mpris.artist, mpris.album].filter(x => x !== "").join(" — ") || mpris.player
            textFormat: Text.PlainText
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        Item { width: 1; height: 5 }
        Slider {
            visible: mpris.lengthSec > 0
            width: parent.width
            enabled: mpris.canSeek
            value: mpris.progress
            onMoved: v => mpris.seekTo(v)
        }
        Item {
            visible: mpris.lengthSec > 0
            width: parent.width; height: 13
            Text {
                text: m.fmt(mpris.positionSec)
                color: Theme.dim; font.family: Theme.font; font.pixelSize: 10
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.right: parent.right
                text: m.fmt(mpris.lengthSec)
                color: Theme.dim; font.family: Theme.font; font.pixelSize: 10
                font.features: { "tnum": 1 }
            }
        }
        Item {
            width: parent.width; height: 40
            Row {
                anchors.centerIn: parent
                spacing: 12
                IconButton { size: 36; icon: "previous"; iconSize: 18; enabled: mpris.canPrevious; onClicked: mpris.previous() }
                IconButton { size: 40; icon: mpris.playing ? "pause" : "play"; iconSize: 20; filled: true; enabled: mpris.canControl; onClicked: mpris.playPause() }
                IconButton { size: 36; icon: "next"; iconSize: 18; enabled: mpris.canNext; onClicked: mpris.next() }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                IconButton { visible: mpris.hasShuffle; icon: "shuffle"; tint: mpris.shuffle ? Theme.accent : Theme.dim; onClicked: mpris.toggleShuffle() }
                IconButton {
                    visible: mpris.hasLoop; icon: "repeat"
                    tint: mpris.loop !== "None" ? Theme.accent : Theme.dim
                    onClicked: mpris.cycleLoop()
                    Text { visible: mpris.loop === "Track"; anchors.right: parent.right; text: "1"; color: Theme.accent; font.pixelSize: 9; font.bold: true }
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "lyrics"
                tint: settings.lyrics ? Theme.accent : Theme.dim
                onClicked: settings.lyrics = !settings.lyrics
            }
        }
    }

    // ---- lyrics ----
    TextButton {
        visible: m.has && !settings.lyrics
        anchors.horizontalCenter: parent.horizontalCenter
        y: 146
        icon: "lyrics"
        text: i18n.tr("lyrics.turnOn")
        onClicked: settings.lyrics = true
    }
    LyricsView {
        visible: m.words
        y: 144
        width: parent.width
        height: parent.height - y
        shown: m.words && m.shown
    }
    // Words that come too early or too late
    Row {
        visible: m.words && lyrics.status === "ok"
        anchors.right: parent.right
        y: 144
        opacity: nudge.hovered ? 1 : 0.35
        Behavior on opacity { NumberAnimation { duration: 150 } }
        HoverHandler { id: nudge }
        IconButton { icon: "minus"; size: 24; iconSize: 12; onClicked: lyrics.offset -= 0.25 }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            horizontalAlignment: Text.AlignHCenter
            text: (lyrics.offset > 0 ? "+" : "") + lyrics.offset.toFixed(2) + " s"
            color: Theme.dim; font.family: Theme.font; font.pixelSize: 10
            TapHandler { onTapped: lyrics.offset = 0 }
        }
        IconButton { icon: "plus"; size: 24; iconSize: 12; onClicked: lyrics.offset += 0.25 }
    }
}
