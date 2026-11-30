import QtQuick

// What an agent wants to know: a permission, a question with choices, or a plan.
Column {
    id: c
    required property var ask       // see Ask in daemon/src/proto.rs
    property int more: 0
    signal decided(var decision)    // an empty one hands it back to the terminal
    spacing: 8

    property var picked: ({})       // question index → list of labels
    property int edits: 0           // counts changes that the answers depend on

    function toggle(q, label, multi) {
        var next = Object.assign({}, picked);
        var list = (next[q] || []).slice();
        var i = list.indexOf(label);
        if (i >= 0) list.splice(i, 1);
        else if (multi) list.push(label);
        else list = [label];
        next[q] = list;
        picked = next;
        edits++;
    }
    function answers() {
        var out = {}, qs = c.ask.questions || [];
        for (var i = 0; i < qs.length; i++) {
            var other = rep.itemAt(i) ? rep.itemAt(i).otherText : "";
            var list = (picked[i] || []).slice();
            if (other !== "") list.push(other);
            if (list.length === 0) return null;
            out[qs[i].question] = list.join(", ");
        }
        return out;
    }

    // ---- what it is about ----
    Rectangle {
        visible: c.ask.body !== ""
        width: parent.width
        height: visible ? Math.min(bodyText.implicitHeight + 16, c.ask.kind === "plan" ? 190 : 120) : 0
        radius: Theme.round(8)
        color: Qt.rgba(0, 0, 0, 0.35)
        clip: true
        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 8
            contentHeight: bodyText.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Text {
                id: bodyText
                width: flick.width
                text: c.ask.body
                textFormat: c.ask.kind === "plan" ? Text.MarkdownText : Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.family: c.ask.kind === "plan" ? Theme.font : Theme.mono
                font.pixelSize: c.ask.kind === "plan" ? 12 : 11
            }
        }
        Rectangle {
            visible: flick.contentHeight > flick.height + 1
            anchors.right: parent.right
            anchors.rightMargin: 2
            y: 8 + flick.visibleArea.yPosition * flick.height
            width: 3; radius: 1.5
            height: Math.max(14, flick.visibleArea.heightRatio * flick.height)
            color: Theme.dim
        }
    }

    // ---- questions ----
    Repeater {
        id: rep
        model: c.ask.kind === "question" ? c.ask.questions : []
        delegate: Column {
            id: q
            required property var modelData
            required property int index
            readonly property string otherText: other.text.trim()
            width: c.width
            spacing: 6
            Text {
                width: parent.width
                text: q.modelData.question || ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            Repeater {
                model: q.modelData.options || []
                delegate: Rectangle {
                    id: opt
                    required property var modelData
                    readonly property bool on: (c.picked[q.index] || []).indexOf(modelData.label) >= 0
                    width: q.width
                    height: optCol.implicitHeight + 12
                    radius: Theme.round(8)
                    color: optMa.containsMouse ? Theme.chipHover : Theme.chip
                    border.width: on ? 1 : 0
                    border.color: Theme.accent
                    Icon {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        visible: opt.on
                        name: "check"; size: 14
                        color: Theme.accent
                    }
                    Column {
                        id: optCol
                        x: 32; y: 6
                        width: parent.width - 42
                        Text {
                            width: parent.width
                            text: opt.modelData.label || ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: opt.modelData.description || ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                    }
                    MouseArea {
                        id: optMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: c.toggle(q.index, opt.modelData.label, q.modelData.multiSelect === true)
                    }
                }
            }
            Field {
                id: other
                width: parent.width
                placeholder: i18n.tr("ask.other")
                onTextChanged: c.edits++
            }
        }
    }
    Field {
        id: feedback
        visible: c.ask.kind === "plan"
        width: parent.width
        placeholder: i18n.tr("ask.feedback")
        onAccepted: if (text.trim() !== "") c.decided({ behavior: "deny", message: text })
    }

    // ---- buttons ----
    Flow {
        width: parent.width
        spacing: 8
        TextButton {
            visible: c.ask.kind === "permission"
            primary: true; tint: Theme.ok; icon: "check"
            text: i18n.tr("ask.allow")
            onClicked: c.decided({ behavior: "allow" })
        }
        TextButton {
            visible: c.ask.kind === "permission" && c.ask.can_remember === true
            tint: Theme.ok
            text: i18n.tr("ask.remember")
            onClicked: c.decided({ behavior: "remember" })
        }
        TextButton {
            visible: c.ask.kind === "question"
            enabled: { var _ = c.edits; return c.answers() !== null; }
            primary: true; tint: Theme.accent; icon: "send"
            text: i18n.tr("ask.send")
            onClicked: c.decided({ behavior: "allow", answers: c.answers() })
        }
        TextButton {
            visible: c.ask.kind === "plan"
            primary: true; tint: Theme.ok; icon: "check"
            text: i18n.tr("ask.approve")
            onClicked: c.decided({ behavior: "allow" })
        }
        TextButton {
            visible: c.ask.kind === "plan"
            enabled: feedback.text.trim() !== ""
            tint: Theme.warn
            text: i18n.tr("ask.sendBack")
            onClicked: c.decided({ behavior: "deny", message: feedback.text })
        }
        TextButton {
            visible: c.ask.kind !== "plan"
            tint: Theme.danger; icon: "close"
            text: i18n.tr("ask.deny")
            onClicked: c.decided({ behavior: "deny" })
        }
        TextButton {
            tint: Theme.dim; icon: "terminal"
            text: i18n.tr("ask.terminal")
            onClicked: c.decided({})
        }
        Text {
            visible: c.more > 0
            height: 28
            verticalAlignment: Text.AlignVCenter
            text: i18n.tr("ask.more").replace("%1", c.more)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 11
        }
    }
}
