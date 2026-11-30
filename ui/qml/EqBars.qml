import QtQuick

// Small equaliser bars that move while music plays.
Row {
    id: eq
    required property color barColor
    property bool active: false
    spacing: 2
    height: 12

    Repeater {
        model: 3
        Rectangle {
            required property int index
            width: 3
            anchors.bottom: parent.bottom
            color: eq.barColor
            height: 4
            SequentialAnimation on height {
                running: eq.active
                loops: Animation.Infinite
                NumberAnimation { to: 12; duration: 260 + index * 90 }
                NumberAnimation { to: 3; duration: 260 + index * 70 }
                onRunningChanged: if (!running) height = 4
            }
        }
    }
}
