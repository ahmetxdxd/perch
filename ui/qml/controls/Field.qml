import QtQuick

// One-line text field.
Rectangle {
    id: f
    property alias text: textInput.text
    property alias input: textInput
    property string placeholder
    property bool sendIcon: false
    signal accepted()
    implicitHeight: 30
    radius: Theme.round(9)
    color: Theme.chip
    border.width: textInput.activeFocus ? 1 : 0
    border.color: Theme.accent

    TextInput {
        id: textInput
        anchors.verticalCenter: parent.verticalCenter
        x: 11
        width: parent.width - (f.sendIcon ? 44 : 22)
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: Theme.accentText
        font.family: Theme.font
        font.pixelSize: 12
        clip: true
        selectByMouse: true
        maximumLength: 2000
        onAccepted: f.accepted()
        Keys.onEscapePressed: focus = false
    }
    Text {
        visible: textInput.text === ""
        anchors.verticalCenter: parent.verticalCenter
        x: 11
        width: parent.width - (f.sendIcon ? 44 : 22)
        elide: Text.ElideRight
        text: f.placeholder
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 12
    }
    // Clicks next to the text also start typing.
    MouseArea {
        anchors.fill: parent
        z: -1
        cursorShape: Qt.IBeamCursor
        onClicked: textInput.forceActiveFocus()
    }
    IconButton {
        visible: f.sendIcon
        anchors.right: parent.right
        anchors.rightMargin: 3
        anchors.verticalCenter: parent.verticalCenter
        size: 24; iconSize: 14
        icon: "send"
        on: textInput.text.trim() !== ""
        enabled: on
        onClicked: f.accepted()
    }
}
