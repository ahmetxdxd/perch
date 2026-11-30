import QtQuick

// Single choice pills. The caller sets the width; they wrap if they do not fit.
Flow {
    id: chips
    property var options: []      // [{ id, label }]
    property string current: ""
    signal picked(string id)
    spacing: 6

    Repeater {
        model: chips.options
        delegate: Rectangle {
            required property var modelData
            readonly property bool on: chips.current === modelData.id
            width: label.implicitWidth + 22; height: 24
            radius: Theme.round(12)
            color: on ? Theme.accent : (ma.containsMouse ? Theme.chipHover : Theme.chip)
            Behavior on color { ColorAnimation { duration: 120 } }
            Text {
                id: label
                anchors.centerIn: parent
                text: parent.modelData.label
                color: parent.on ? Theme.accentText : Theme.text
                font.family: Theme.font
                font.pixelSize: 12
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: chips.picked(parent.modelData.id)
            }
        }
    }
}
