import QtQuick

// Round button with an icon.
Item {
    id: b
    required property var theme
    property string icon
    property real size: 28
    property real iconSize: 16
    property color tint: theme.text
    property bool on: false
    property bool filled: false
    signal clicked()
    implicitWidth: size
    implicitHeight: size
    opacity: enabled ? 1 : 0.35
    scale: ma.pressed ? 0.92 : 1
    Behavior on scale { NumberAnimation { duration: 90 } }

    Rectangle {
        anchors.fill: parent
        radius: b.theme.round(height / 2)
        color: b.on ? b.theme.accent
             : ma.containsMouse ? b.theme.chipHover : b.filled ? b.theme.chip : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    Icon {
        anchors.centerIn: parent
        name: b.icon
        size: b.iconSize
        color: b.on ? b.theme.accentText : b.tint
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
