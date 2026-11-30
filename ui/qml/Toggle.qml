import QtQuick

// Label and switch. The caller sets the width.
Item {
    id: tg
    required property var theme
    property string label
    property bool checked: false
    signal toggled(bool value)
    implicitWidth: 200
    height: 30

    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - knob.width - 8
        text: tg.label
        color: tg.theme.text
        font.family: tg.theme.font
        font.pixelSize: 12
        elide: Text.ElideRight
    }
    Rectangle {
        id: knob
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 18
        radius: tg.theme.round(9)
        color: tg.checked ? tg.theme.accent : tg.theme.chip
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            width: 12; height: 12; y: 3
            x: tg.checked ? 19 : 3
            radius: tg.theme.round(6)
            color: tg.checked ? tg.theme.accentText : tg.theme.dim
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: tg.toggled(!tg.checked)
    }
}
