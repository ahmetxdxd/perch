import QtQuick

// The line that is sung right now, rolling in from below. Filled from left to right as
// it is sung, if the user likes that.
Item {
    id: ll
    required property var theme
    property int pixelSize: 12
    property bool centered: false
    readonly property int at: { var _ = mpris.positionSec, __ = lyrics.lines, ___ = lyrics.offset; return lyrics.lineAt(mpris.positionSec); }
    readonly property string words: lyrics.status !== "ok" ? "" : at < 0 ? "♪" : lyrics.lines[at].text || "♪"
    readonly property real progress: at < 0 ? 0 : lyrics.lineProgress(at, mpris.positionSec)
    implicitHeight: Math.round(pixelSize * 1.5)
    implicitWidth: Math.min(settings.lyricsWidth, now.implicitWidth)
    clip: true

    property string shownText: ""
    property string lastText: ""
    Component.onCompleted: shownText = words
    onWordsChanged: {
        if (words === shownText) return;
        lastText = shownText;
        shownText = words;
        if (!theme.still) roll.restart();
    }
    ParallelAnimation {
        id: roll
        NumberAnimation { target: now; property: "y"; from: ll.height; to: now.rest; duration: ll.theme.ms(320); easing.type: Easing.OutQuint }
        NumberAnimation { target: now; property: "opacity"; from: 0; to: 1; duration: ll.theme.ms(260) }
        NumberAnimation { target: gone; property: "y"; from: gone.rest; to: -ll.height; duration: ll.theme.ms(320); easing.type: Easing.OutQuint }
        NumberAnimation { target: gone; property: "opacity"; from: 0.8; to: 0; duration: ll.theme.ms(220) }
    }
    component Words: Text {
        readonly property real rest: (ll.height - height) / 2
        width: ll.width
        y: rest
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
        horizontalAlignment: ll.centered ? Text.AlignHCenter : Text.AlignLeft
        font.family: ll.theme.font
        font.pixelSize: ll.pixelSize
        font.weight: Font.DemiBold
    }
    Words { id: gone; text: ll.lastText; color: ll.theme.dim; opacity: 0 }
    Words {
        id: now
        text: ll.shownText
        color: settings.lyricsFill ? ll.theme.dim : ll.theme.text
        Item {
            visible: settings.lyricsFill
            x: ll.centered ? (now.width - now.paintedWidth) / 2 : 0
            width: now.paintedWidth * ll.progress
            height: parent.height
            clip: true
            Text {
                width: now.paintedWidth + 1
                text: now.text
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: Text.ElideRight
                color: ll.theme.text
                font: now.font
            }
        }
    }
}
