import QtQuick

// One-line text field.
Rectangle {
    id: f
    required property var theme
    property alias text: textInput.text
    property alias input: textInput
    property string placeholder
    property bool sendIcon: false
    signal accepted()
    implicitHeight: 30
    radius: theme.round(9)
    color: theme.chip
    border.width: textInput.activeFocus ? 1 : 0
    border.color: theme.accent

    TextInput {
        id: textInput
        anchors.verticalCenter: parent.verticalCenter
        x: 11
        width: parent.width - (f.sendIcon ? 44 : 22)
        color: f.theme.text
        selectionColor: f.theme.accent
        selectedTextColor: f.theme.accentText
        font.family: f.theme.font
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
        color: f.theme.dim
        font.family: f.theme.font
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
        theme: f.theme
        size: 24; iconSize: 14
        icon: "send"
        on: textInput.text.trim() !== ""
        enabled: on
        onClicked: f.accepted()
    }
}
