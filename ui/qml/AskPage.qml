import QtQuick

// Quick questions to the user's own command line agent.
Item {
    id: p
    required property var theme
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
        theme: p.theme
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
            theme: p.theme; icon: "folder"; size: 28; iconSize: 15
            tint: settings.askDir !== "" ? p.theme.accent : p.theme.dim
            onClicked: settings.askDir = windowHelper.pickFolder(i18n.tr("chat.folder"))
        }
        IconButton {
            theme: p.theme; icon: "trash"; size: 28; iconSize: 15; tint: p.theme.dim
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
        color: p.theme.dim
        font.family: p.theme.font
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
                radius: p.theme.round(12)
                color: msg.mine ? Qt.alpha(p.theme.accent, 0.22) : p.theme.chip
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
                    color: msg.m.error ? p.theme.danger : msg.m.text === "" ? p.theme.dim : p.theme.text
                    selectionColor: p.theme.accent
                    font.family: p.theme.font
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
                theme: p.theme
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
        radius: p.theme.round(6)
        color: p.theme.chip
        clip: true
        Image {
            anchors.fill: parent
            source: assistant.attachment !== "" ? "file://" + assistant.attachment : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        IconButton {
            anchors.right: parent.right
            theme: p.theme; icon: "close"; size: 20; iconSize: 11; filled: true
            onClicked: assistant.dropAttachment()
        }
    }
    IconButton {
        id: cam
        anchors.bottom: parent.bottom
        theme: p.theme; icon: "camera"; size: 34; iconSize: 17; filled: true
        visible: p.current === "claude"
        enabled: !assistant.busy
        onClicked: p.screenshotWanted()
    }
    Field {
        id: field
        theme: p.theme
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
        theme: p.theme; icon: "stop"; size: 34; filled: true; tint: p.theme.danger
        onClicked: assistant.stop()
    }
}
