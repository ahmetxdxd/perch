import QtQuick

// Horizontal slider, 0 to 1. Reacts to clicks, drags and the wheel.
Item {
    id: sl
    required property var theme
    property real value: 0
    property bool thick: false
    property color tint: theme.accent
    signal moved(real value)
    readonly property bool pressed: ma.pressed
    implicitHeight: 16

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: (sl.thick ? 6 : 4) + (ma.containsMouse || ma.pressed ? 2 : 0)
        radius: sl.theme.round(height / 2)
        color: sl.theme.chip
        Behavior on height { NumberAnimation { duration: 100 } }
        Rectangle {
            width: Math.max(parent.width * Math.max(0, Math.min(1, sl.value)), sl.value > 0 ? height : 0)
            height: parent.height
            radius: parent.radius
            color: sl.tint
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        anchors.topMargin: -4; anchors.bottomMargin: -4
        enabled: sl.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function go(m) { sl.moved(Math.max(0, Math.min(1, m.x / width))); }
        onPressed: m => go(m)
        onPositionChanged: m => { if (pressed) go(m); }
        onWheel: w => sl.moved(Math.max(0, Math.min(1, sl.value + (w.angleDelta.y > 0 ? 0.03 : -0.03))))
    }
}
