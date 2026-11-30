import QtQuick

// The user's own widgets on a grid of four columns. While editing they can be dragged into
// another order, made larger or smaller, removed, and others added.
Item {
    id: h
    required property var theme
    required property date now
    property bool editing: false
    signal openTab(string id)

    readonly property int gap: 8
    readonly property real cellW: (width - 3 * gap) / 4
    readonly property int cellH: 84
    readonly property var sizesOf: ({
        clock: ["small", "wide", "large"], date: ["small"], weather: ["small", "wide", "large"], event: ["wide", "large"],
        month: ["large"], media: ["wide", "large"], lyrics: ["wide", "large"], volume: ["wide"], wifi: ["small", "wide"],
        bluetooth: ["small", "wide"], limits: ["wide"], agents: ["wide", "large"], focus: ["small", "wide"], battery: ["small"],
        system: ["small", "wide"], note: ["wide", "large"], links: ["wide", "large"], clipboard: ["wide", "large"],
        files: ["small", "wide"], actions: ["wide", "large"], world: ["wide", "large"], mascot: ["small", "large"]
    })
    readonly property var presets: ({
        everyday: ["clock:wide", "wifi:small", "bluetooth:small", "weather:wide", "volume:wide", "event:wide", "media:wide", "limits:wide", "focus:small", "battery:small"],
        planner: ["month:large", "event:large", "note:wide", "clock:wide"],
        music: ["media:large", "lyrics:large", "volume:wide", "clock:wide"],
        work: ["agents:large", "event:wide", "limits:wide", "focus:wide", "system:wide", "links:wide", "clipboard:wide"],
        calm: ["clock:large", "mascot:large"]
    })
    // [{ id, size }]; unknown ones are left out, hidden ones wait until they are useful again.
    readonly property var items: settings.homeWidgets.map(x => ({ id: x.split(":")[0], size: x.split(":")[1] }))
        .filter(x => sizesOf[x.id] !== undefined).map(x => ({ id: x.id, size: sizesOf[x.id].indexOf(x.size) >= 0 ? x.size : sizesOf[x.id][0] }))
    readonly property var shownItems: items.filter(x => editing || useful(x.id))
    readonly property var missing: Object.keys(sizesOf).filter(id => !items.some(x => x.id === id))

    function useful(id) {
        switch (id) {
        case "weather": return settings.showWeather && weather.ok;
        case "wifi": return settings.showRadios && radios.hasWifi;
        case "bluetooth": return settings.showRadios && radios.hasBluetooth;
        case "volume": return volume.available;
        case "battery": return battery.present;
        case "media": case "lyrics": return settings.showMedia;
        case "limits": return settings.showAgents && limitRows.length > 0;
        case "agents": return settings.showAgents;
        case "event": case "month": return settings.showCalendar;
        case "system": return settings.showSystem;
        case "focus": return settings.showFocus;
        case "note": case "clipboard": case "files": return settings.showTools;
        case "actions": return actions.list.length > 0;
        case "links": return settings.links.length > 0;
        }
        return true;
    }
    readonly property var limitRows: {
        var c = bridge.usage.claude || ({}), t = h.now.getTime();
        return ["five_hour", "seven_day"].filter(k => c[k] && c[k].resets * 1000 > t);
    }
    function spanOf(size) { return size === "large" ? [2, 2] : size === "wide" ? [2, 1] : [1, 1]; }

    // Every widget goes to the first place it fits.
    readonly property var layout: {
        var taken = {}, out = [], rows = 0;
        shownItems.forEach(it => {
            var s = spanOf(it.size);
            for (var y = 0; ; y++) {
                for (var x = 0; x + s[0] <= 4; x++) {
                    var free = true;
                    for (var i = 0; i < s[0] && free; i++)
                        for (var j = 0; j < s[1] && free; j++) free = !taken[(x + i) + "," + (y + j)];
                    if (!free) continue;
                    for (i = 0; i < s[0]; i++) for (j = 0; j < s[1]; j++) taken[(x + i) + "," + (y + j)] = true;
                    rows = Math.max(rows, y + s[1]);
                    out.push({ x: x, y: y, w: s[0], h: s[1] });
                    return;
                }
            }
        });
        return { places: out, rows: rows };
    }
    readonly property int gridHeight: Math.max(1, layout.rows) * (cellH + gap) - gap
    implicitHeight: gridHeight + (editing ? tray.implicitHeight + 14 : 0)

    function store(list) { settings.homeWidgets = list.map(x => x.id + ":" + x.size); }
    function removeWidget(id) { store(items.filter(x => x.id !== id)); }
    function nextSize(id) {
        store(items.map(x => {
            if (x.id !== id) return x;
            var s = sizesOf[id];
            return { id: id, size: s[(s.indexOf(x.size) + 1) % s.length] };
        }));
    }
    function addWidget(id) { store(items.concat([{ id: id, size: sizesOf[id][0] }])); }
    function moveTo(id, target) {
        if (id === target) return;
        var list = items.slice(), from = list.findIndex(x => x.id === id), to = list.findIndex(x => x.id === target);
        if (from < 0 || to < 0) return;
        var it = list.splice(from, 1)[0];
        list.splice(to, 0, it);
        store(list);
    }
    function widgetAt(px, py) {
        var cx = Math.floor(px / (cellW + gap)), cy = Math.floor(py / (cellH + gap));
        for (var i = 0; i < layout.places.length; i++) {
            var p = layout.places[i];
            if (cx >= p.x && cx < p.x + p.w && cy >= p.y && cy < p.y + p.h) return shownItems[i].id;
        }
        return "";
    }

    Text {
        visible: h.shownItems.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 34
        text: i18n.tr("home.empty")
        color: h.theme.dim
        font.family: h.theme.font
        font.pixelSize: 13
    }

    // The widgets stay the same objects while they are moved or resized.
    ListModel { id: lm }
    onShownItemsChanged: sync()
    Component.onCompleted: sync()
    function sync() {
        var want = shownItems.map(x => x.id);
        for (var i = lm.count - 1; i >= 0; i--) if (want.indexOf(lm.get(i).wid) < 0) lm.remove(i);
        want.forEach(id => {
            for (var k = 0; k < lm.count; k++) if (lm.get(k).wid === id) return;
            lm.append({ wid: id });
        });
    }

    Repeater {
        model: lm
        delegate: Item {
            id: slot
            required property string wid
            readonly property int at: h.shownItems.findIndex(x => x.id === wid)
            readonly property var place: h.layout.places[at] || ({ x: 0, y: 0, w: 1, h: 1 })
            readonly property bool held: drag.active
            property real heldX: 0
            property real heldY: 0
            x: held ? heldX : place.x * (h.cellW + h.gap)
            y: held ? heldY : place.y * (h.cellH + h.gap)
            width: place.w * (h.cellW + h.gap) - h.gap
            height: place.h * (h.cellH + h.gap) - h.gap
            z: held ? 5 : 0
            visible: at >= 0
            Behavior on x { enabled: h.editing && !slot.held && !h.theme.still; NumberAnimation { duration: h.theme.ms(170); easing.type: Easing.OutCubic } }
            Behavior on y { enabled: h.editing && !slot.held && !h.theme.still; NumberAnimation { duration: h.theme.ms(170); easing.type: Easing.OutCubic } }

            HomeWidget {
                anchors.fill: parent
                theme: h.theme
                now: h.now
                wid: slot.wid
                size: slot.at >= 0 ? h.shownItems[slot.at].size : "small"
                limitRows: h.limitRows
                enabled: !h.editing
                opacity: h.editing && !h.useful(slot.wid) ? 0.45 : 1
                scale: slot.held ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: h.theme.ms(120) } }
                onOpenTab: id => h.openTab(id)
            }
            Rectangle {
                visible: h.editing
                anchors.fill: parent
                radius: h.theme.round(12)
                color: "transparent"
                border.width: 1
                border.color: slot.held ? h.theme.accent : h.theme.dim
                HoverHandler { cursorShape: Qt.SizeAllCursor }
            }
            DragHandler {
                id: drag
                enabled: h.editing
                target: null
                property point grab
                onActiveChanged: if (active) grab = Qt.point(centroid.position.x, centroid.position.y)
                onCentroidChanged: {
                    if (!active) return;
                    var p = h.mapFromItem(null, centroid.scenePosition);
                    slot.heldX = p.x - grab.x;
                    slot.heldY = p.y - grab.y;
                    var over = h.widgetAt(p.x, p.y);
                    if (over !== "" && over !== slot.wid && over !== last) h.moveTo(slot.wid, over);
                    last = over;
                }
                // One move per widget that is crossed, so that nothing flips back and forth
                property string last: ""
            }
            Row {
                visible: h.editing
                anchors.right: parent.right
                anchors.margins: 3
                anchors.top: parent.top
                spacing: 2
                IconButton { visible: h.sizesOf[slot.wid].length > 1; theme: h.theme; icon: "size"; size: 24; iconSize: 13; on: true; onClicked: h.nextSize(slot.wid) }
                IconButton { theme: h.theme; icon: "close"; size: 24; iconSize: 12; on: true; onClicked: h.removeWidget(slot.wid) }
            }
        }
    }

    // ---- what can be added ----
    Column {
        id: tray
        visible: h.editing
        y: h.gridHeight + 14
        width: parent.width
        spacing: 8
        Text { text: i18n.tr("home.add"); color: h.theme.dim; font.family: h.theme.font; font.pixelSize: 11 }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: h.missing
                TextButton {
                    required property string modelData
                    theme: h.theme
                    implicitHeight: 26
                    icon: "plus"
                    text: i18n.tr("widget." + modelData)
                    onClicked: h.addWidget(modelData)
                }
            }
        }
        Text { text: i18n.tr("home.presets"); color: h.theme.dim; font.family: h.theme.font; font.pixelSize: 11 }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: Object.keys(h.presets)
                TextButton {
                    required property string modelData
                    theme: h.theme
                    implicitHeight: 26
                    text: i18n.tr("preset." + modelData)
                    onClicked: settings.homeWidgets = h.presets[modelData]
                }
            }
        }
    }
}
