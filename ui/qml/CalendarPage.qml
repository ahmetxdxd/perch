import QtQuick

// A month on the left; on the right the chosen day, and a line to add something to it.
Item {
    id: p
    required property var theme
    required property date now
    property bool shown: false
    signal settingsWanted()
    implicitHeight: 300
    readonly property string today: Qt.formatDate(now, "yyyy-MM-dd")
    property string day: today
    property int year: now.getFullYear()
    property int month: now.getMonth() + 1
    property string repeat: ""
    readonly property var events: { var _ = calendar.revision; return calendar.eventsOn(day); }
    readonly property date dayDate: { var a = day.split("-"); return new Date(Number(a[0]), Number(a[1]) - 1, Number(a[2])); }
    // Opens on today.
    onShownChanged: if (shown) pick(today)

    function pick(d) {
        day = d;
        var a = d.split("-");
        year = Number(a[0]);
        month = Number(a[1]);
    }
    function step(n) {
        var d = new Date(year, month - 1 + n, 1);
        year = d.getFullYear();
        month = d.getMonth() + 1;
    }
    function clock(ms) { return Qt.formatTime(new Date(ms), settings.use24h ? "HH:mm" : "h:mm AP"); }
    function times(e) {
        if (e.allDay) return i18n.tr("cal.allDay");
        var from = new Date(e.start), to = new Date(e.end);
        return clock(e.start) + (e.end > e.start ? " – " + clock(e.end) : "");
    }
    function add() {
        if (!calendar.add(line.text, day, repeat)) return;
        line.text = "";
        repeat = "";
    }

    // ---- month ----
    Item {
        id: left
        width: Math.min(300, p.width * 0.54)
        height: parent.height
        Text {
            id: title
            y: 4
            text: new Date(p.year, p.month - 1, 1).toLocaleDateString(Qt.locale("en_GB"), "MMMM yyyy")
            color: p.theme.text
            font.family: p.theme.font
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
        Row {
            anchors.right: parent.right
            IconButton { theme: p.theme; icon: "left"; onClicked: p.step(-1) }
            IconButton { theme: p.theme; icon: "calendar"; tint: p.theme.accent; onClicked: p.pick(p.today) }
            IconButton { theme: p.theme; icon: "right"; onClicked: p.step(1) }
        }
        MonthGrid {
            y: 34
            width: parent.width
            height: parent.height - y
            theme: p.theme
            now: p.now
            year: p.year
            month: p.month
            selected: p.day
            onPicked: d => p.pick(d)
        }
        WheelHandler {
            target: null
            property double last: 0
            onWheel: e => {
                if (Date.now() - last < 220 || Math.abs(e.angleDelta.y) < 30) return;
                last = Date.now();
                p.step(e.angleDelta.y < 0 ? 1 : -1);
            }
        }
    }

    // ---- day ----
    Item {
        x: left.width + 20
        width: parent.width - x
        height: parent.height
        Text {
            y: 4
            text: (p.day === p.today ? i18n.tr("cal.today") + " · " : "") + p.dayDate.toLocaleDateString(Qt.locale("en_GB"), "ddd, d MMM")
            color: p.theme.text
            font.family: p.theme.font
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        IconButton {
            anchors.right: parent.right
            theme: p.theme; icon: "settings"; tint: p.theme.dim
            onClicked: p.settingsWanted()
        }
        ListView {
            id: list
            y: 34
            width: parent.width
            height: parent.height - y - 72
            clip: true
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            model: p.events
            delegate: Rectangle {
                id: ev
                required property var modelData
                readonly property bool over: !modelData.allDay && modelData.end < p.now.getTime()
                width: list.width
                height: col.implicitHeight + 14
                radius: p.theme.round(9)
                color: hov.hovered ? p.theme.chipHover : p.theme.chip
                opacity: over ? 0.55 : 1
                HoverHandler { id: hov }
                Rectangle { x: 0; y: 6; width: 3; height: parent.height - 12; radius: p.theme.round(1.5); color: ev.modelData.color || p.theme.accent }
                Column {
                    id: col
                    x: 12; y: 7
                    width: parent.width - x - 8 - acts.width
                    Text { width: parent.width; text: ev.modelData.title; textFormat: Text.PlainText; color: p.theme.text; font.family: p.theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text {
                        width: parent.width
                        text: p.times(ev.modelData) + (ev.modelData.repeats ? "  ↻" : "") + (ev.modelData.location && ev.modelData.location !== ev.modelData.link ? "  ·  " + ev.modelData.location.replace(/\s+/g, " ") : "")
                        textFormat: Text.PlainText
                        color: p.theme.dim; font.family: p.theme.font; font.pixelSize: 11; elide: Text.ElideRight
                    }
                }
                Row {
                    id: acts
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    IconButton { visible: ev.modelData.link !== ""; theme: p.theme; icon: "link"; size: 26; iconSize: 14; tint: p.theme.accent; onClicked: Qt.openUrlExternally(ev.modelData.link) }
                    IconButton { visible: actions.list.length > 0 && hov.hovered; theme: p.theme; icon: "bolt"; size: 26; iconSize: 14; tint: p.theme.dim; onClicked: menu.show("event", actions.eventData(ev.modelData), ev.modelData.title) }
                    IconButton { visible: ev.modelData.own && hov.hovered; theme: p.theme; icon: "trash"; size: 26; iconSize: 14; tint: p.theme.danger; onClicked: calendar.remove(ev.modelData.uid, ev.modelData.calendar || "") }
                }
            }
        }
        Text {
            visible: p.events.length === 0
            x: list.x; y: list.y
            width: list.width; height: list.height
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.WordWrap
            text: i18n.tr(settings.calSources.length === 0 && google.calendars.length === 0 ? "cal.connect" : "cal.free")
            color: p.theme.dim
            font.family: p.theme.font
            font.pixelSize: 12
        }
        Field {
            id: line
            theme: p.theme
            y: parent.height - 64
            width: parent.width
            placeholder: i18n.tr("cal.add")
            sendIcon: true
            onAccepted: p.add()
        }
        // A click goes to the next kind of repetition.
        TextButton {
            readonly property var kinds: ["", "daily", "weekly", "monthly", "yearly"]
            theme: p.theme
            y: parent.height - 27
            implicitHeight: 26
            icon: "repeat"
            tint: p.repeat === "" ? p.theme.dim : p.theme.accent
            text: i18n.tr("repeat." + p.repeat)
            onClicked: p.repeat = kinds[(kinds.indexOf(p.repeat) + 1) % kinds.length]
        }
    }
    ActionMenu { id: menu; theme: p.theme; width: parent.width; anchors.bottom: parent.bottom }
}
