import QtQuick

// A row whose items can be dragged into another order. The root of `itemDelegate` needs
// two properties, which are filled in here: `tid` (the item's id) and `ghost` (whether it
// is the copy that follows the cursor).
//
// While dragging, the real item keeps its (invisible) place. The target position is the
// number of other items left of the cursor, which cannot flicker: after a move the
// neighbour's centre stays on the same side of the cursor.
Item {
    id: rf
    property var ids: []
    property Component itemDelegate
    property int spacing: 6
    property string draggingId: ""
    readonly property bool dragging: draggingId !== ""
    property real grabX: 0
    property real ghostX: 0
    signal reordered(var ids)

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    ListModel { id: lm }

    function current() {
        var a = [];
        for (var i = 0; i < lm.count; i++) a.push(lm.get(i).tid);
        return a;
    }
    function indexOfId(id) {
        for (var i = 0; i < lm.count; i++) if (lm.get(i).tid === id) return i;
        return -1;
    }
    function sameAs(a, b) {
        if (a.length !== b.length) return false;
        for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
        return true;
    }
    function sync() {
        if (dragging || sameAs(current(), ids)) return;
        lm.clear();
        for (var i = 0; i < ids.length; i++) lm.append({ tid: ids[i] });
    }
    onIdsChanged: sync()
    Component.onCompleted: sync()

    // p: position of the cursor in this item
    function follow(p) {
        ghostX = Math.max(0, Math.min(row.width - ghost.width, p.x - grabX));
        var n = 0;
        for (var i = 0; i < row.children.length; i++) {
            var c = row.children[i];
            if (c.tid === undefined || c.tid === draggingId) continue; // the Repeater or the dragged item
            if (c.x + c.width / 2 < p.x) n++;
        }
        var from = indexOfId(draggingId);
        if (from >= 0 && n !== from) lm.move(from, n, 1);
    }

    Row {
        id: row
        spacing: rf.spacing
        move: Transition { NumberAnimation { properties: "x"; duration: 130; easing.type: Easing.OutCubic } }

        Repeater {
            model: lm
            delegate: Item {
                id: slot
                required property string tid
                required property int index
                width: ld.item ? ld.item.width : 0
                height: ld.item ? ld.item.height : 0
                opacity: rf.draggingId === tid ? 0 : 1

                Loader { id: ld; sourceComponent: rf.itemDelegate }
                Binding { target: ld.item; property: "tid"; value: slot.tid; when: ld.item !== null }

                DragHandler {
                    target: null
                    yAxis.enabled: false
                    onActiveChanged: {
                        if (active) {
                            rf.grabX = centroid.position.x;
                            rf.draggingId = slot.tid;
                            rf.follow(rf.mapFromItem(null, centroid.scenePosition));
                        } else if (rf.draggingId === slot.tid) {
                            rf.draggingId = "";
                            rf.reordered(rf.current());
                        }
                    }
                    onCentroidChanged: if (active) rf.follow(rf.mapFromItem(null, centroid.scenePosition))
                }
            }
        }
    }

    // The copy that follows the cursor
    Loader {
        id: ghost
        active: rf.dragging
        sourceComponent: rf.itemDelegate
        x: rf.ghostX
        z: 10
        scale: 1.06
        onLoaded: { item.ghost = true; item.tid = rf.draggingId; }
    }
}
