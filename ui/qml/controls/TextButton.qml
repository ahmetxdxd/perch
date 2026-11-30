import QtQuick

// Pill button with an optional icon. `primary` fills it with the tint.
Rectangle {
    id: b
    property string text
    property string icon: ""
    property color tint: Theme.text
    property bool primary: false
    signal clicked()
    readonly property color fg: !primary ? tint : Theme.contrast(tint)
    implicitWidth: row.implicitWidth + 24
    implicitHeight: 28
    radius: Theme.round(height / 2)
    opacity: enabled ? 1 : 0.4
    color: primary ? (ma.containsMouse ? Qt.lighter(tint, 1.12) : tint)
                   : ma.containsMouse ? Theme.chipHover : Theme.chip
    Behavior on color { ColorAnimation { duration: 120 } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Icon {
            visible: b.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: b.icon
            size: 13
            color: b.fg
        }
        Text {
            visible: b.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: b.text
            color: b.fg
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: b.primary ? Font.DemiBold : Font.Normal
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
