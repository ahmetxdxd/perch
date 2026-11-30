import QtQuick

// All words of the song. The line that is sung stays in the middle; a click goes there in
// the song, and scrolling by hand pauses the following for a moment.
Item {
    id: lv
    required property var theme
    property bool shown: true
    readonly property bool timed: lyrics.status === "ok"
    readonly property int at: { var _ = mpris.positionSec, __ = lyrics.lines, ___ = lyrics.offset; return lyrics.lineAt(mpris.positionSec); }
    onAtChanged: follow()
    onShownChanged: if (shown) Qt.callLater(jump)
    Connections { target: lyrics; function onChanged() { Qt.callLater(lv.jump); } }

    function follow() {
        if (!shown || !timed || pause.running || list.moving) return;
        list.currentIndex = Math.max(0, at);
    }
    function jump() {
        if (!timed) { list.positionViewAtBeginning(); return; }
        list.currentIndex = Math.max(0, at);
        list.positionViewAtIndex(list.currentIndex, ListView.Center);
    }
    Timer { id: pause; interval: 3500; onTriggered: lv.follow() }

    Text {
        visible: lyrics.lines.length === 0
        anchors.centerIn: parent
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: i18n.tr("lyrics." + (lyrics.status || "none"))
        color: lv.theme.dim
        font.family: lv.theme.font
        font.pixelSize: 13
    }
    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: lyrics.lines
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        topMargin: lv.timed ? height * 0.4 : 4
        bottomMargin: lv.timed ? height * 0.4 : 4
        highlightFollowsCurrentItem: lv.timed
        preferredHighlightBegin: height * 0.4
        preferredHighlightEnd: height * 0.4 + 30
        highlightRangeMode: lv.timed ? ListView.ApplyRange : ListView.NoHighlightRange
        highlightMoveDuration: lv.theme.ms(420)
        onMovementEnded: pause.restart()
        onMovementStarted: pause.restart()
        WheelHandler {
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => {
                pause.restart();
                list.contentY = Math.max(list.originY - list.topMargin, Math.min(list.originY + list.contentHeight + list.bottomMargin - list.height, list.contentY - e.angleDelta.y * 0.5));
            }
        }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: lv.timed && index === lv.at
            readonly property int far: lv.timed ? Math.abs(index - lv.at) : 0
            width: list.width
            height: words.implicitHeight
            opacity: on || !lv.timed ? 1 : hov.hovered ? 0.85 : Math.max(0.28, 0.62 - far * 0.09)
            Behavior on opacity { NumberAnimation { duration: lv.theme.ms(250) } }
            Text {
                id: words
                width: parent.width
                horizontalAlignment: settings.lyricsAlign === "left" ? Text.AlignLeft : Text.AlignHCenter
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: row.modelData.text || (lv.timed ? "♪" : " ")
                color: row.on ? lv.theme.accent : lv.theme.text
                font.family: lv.theme.font
                font.pixelSize: lv.timed ? settings.lyricsSize : Math.max(12, settings.lyricsSize - 3)
                font.weight: lv.timed ? Font.DemiBold : Font.Normal
                scale: row.on ? 1 : 0.94
                transformOrigin: settings.lyricsAlign === "left" ? Item.Left : Item.Center
                Behavior on scale { NumberAnimation { duration: lv.theme.ms(250); easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: lv.theme.ms(200) } }
            }
            HoverHandler { id: hov; enabled: lv.timed && mpris.canSeek; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                enabled: lv.timed && mpris.canSeek
                onTapped: { pause.stop(); mpris.seekToSec(Math.max(0, row.modelData.t - lyrics.offset)); }
            }
        }
    }
}
