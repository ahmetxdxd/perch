import QtQuick

// Quick questions to the user's own command line agent.
Item {
    id: p
    property bool shown: false
    implicitHeight: 330
    signal screenshotWanted()

    onShownChanged: if (shown) assistant.refresh()
    function compose(text) {
        field.text = text;
        field.input.forceActiveFocus();
    }
    function submit() {
        if (field.text.trim() === "" || assistant.busy) return;
        assistant.send(current, field.text, settings.askDir);
        field.text = "";
    }
    readonly property string current: {
        var ids = assistant.agents.map(x => x.id);
        return ids.indexOf(settings.askAgent) >= 0 ? settings.askAgent : (ids[0] || "");
    }

    Chips {
        id: chips
        width: parent.width - tools.width - 10
        options: assistant.agents
        current: p.current
        onPicked: id => settings.askAgent = id
    }
    Row {
        id: tools
        anchors.right: parent.right
        y: -2
        IconButton {
            icon: "folder"; size: 28; iconSize: 15
            tint: settings.askDir !== "" ? Theme.accent : Theme.dim
            onClicked: settings.askDir = windowHelper.pickFolder(i18n.tr("chat.folder"))
        }
        IconButton {
            icon: "trash"; size: 28; iconSize: 15; tint: Theme.dim
            enabled: assistant.messages.length > 0
            onClicked: assistant.clear()
        }
    }

    Text {
        visible: assistant.messages.length === 0
        anchors.centerIn: list
        width: 320
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: assistant.agents.length > 0 ? i18n.tr("chat.empty") : i18n.tr("chat.noAgent")
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 12
    }
    ListView {
        id: list
        y: Math.max(chips.height, 24) + 10
        width: parent.width
        height: field.y - y - 10 - (shot.visible ? shot.height + 6 : 0) - (attached.visible ? attached.height + 6 : 0)
        clip: true
        spacing: 8
        boundsBehavior: Flickable.StopAtBounds
        // An index model, so that a growing answer does not rebuild the list
        model: assistant.messages.length
        onContentHeightChanged: if (!moving) Qt.callLater(positionViewAtEnd)
        delegate: Item {
            id: msg
            required property int index
            readonly property var m: assistant.messages[index] || ({ who: "", text: "" })
            readonly property bool mine: m.who === "user"
            width: list.width
            height: bubble.height
            Rectangle {
                id: bubble
                anchors.right: msg.mine ? parent.right : undefined
                width: Math.min(list.width * (msg.mine ? 0.8 : 1), txt.implicitWidth + 24)
                height: txt.implicitHeight + 16
                radius: Theme.round(12)
                color: msg.mine ? Qt.alpha(Theme.accent, 0.22) : Theme.chip
                TextEdit {
                    id: txt
                    x: 12; y: 8
                    width: list.width * (msg.mine ? 0.8 : 1) - 24
                    readOnly: true
                    selectByMouse: true
                    activeFocusOnPress: false
                    text: msg.m.text !== "" ? msg.m.text : i18n.tr("chat.thinking")
                    textFormat: msg.mine || msg.m.text === "" ? TextEdit.PlainText : TextEdit.MarkdownText
                    wrapMode: TextEdit.Wrap
                    color: msg.m.error ? Theme.danger : msg.m.text === "" ? Theme.dim : Theme.text
                    selectionColor: Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 12
                    onLinkActivated: url => Qt.openUrlExternally(url)
                }
            }
        }
    }

    // Attached files
    Flow {
        id: attached
        visible: assistant.files.length > 0
        anchors.bottom: shot.visible ? shot.top : field.top
        anchors.bottomMargin: 8
        width: parent.width
        spacing: 6
        Repeater {
            model: assistant.files
            TextButton {
                required property string modelData
                implicitHeight: 24
                icon: "close"
                text: modelData.split("/").pop()
                onClicked: assistant.detach(modelData)
            }
        }
    }

    // Attached screenshot
    Rectangle {
        id: shot
        visible: assistant.attachment !== ""
        anchors.bottom: field.top
        anchors.bottomMargin: 8
        width: 88; height: 50
        radius: Theme.round(6)
        color: Theme.chip
        clip: true
        Image {
            anchors.fill: parent
            source: assistant.attachment !== "" ? "file://" + assistant.attachment : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        IconButton {
            anchors.right: parent.right
            icon: "close"; size: 20; iconSize: 11; filled: true
            onClicked: assistant.dropAttachment()
        }
    }
    IconButton {
        id: cam
        anchors.bottom: parent.bottom
        icon: "camera"; size: 34; iconSize: 17; filled: true
        visible: p.current === "claude"
        enabled: !assistant.busy
        onClicked: p.screenshotWanted()
    }
    Field {
        id: field
        anchors.bottom: parent.bottom
        x: cam.visible ? 42 : 0
        width: parent.width - x - (assistant.busy ? 42 : 0)
        height: 34
        placeholder: i18n.tr("chat.placeholder")
        sendIcon: true
        onAccepted: p.submit()
    }
    IconButton {
        visible: assistant.busy
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        icon: "stop"; size: 34; filled: true; tint: Theme.danger
        onClicked: assistant.stop()
    }
}
