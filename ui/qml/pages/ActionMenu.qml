import QtQuick

// A strip with the actions that fit something: files, a text or an event.
Rectangle {
    id: m
    property var what: null             // what the actions get; null hides the strip
    property string when: "text"
    property string title: ""
    // Actions without a trigger of their own fit everything.
    readonly property var fitting: actions.list.filter(a => a.when === when || a.when === "manual")
    function show(kind, data, text) {
        when = kind;
        title = text || "";
        what = data;
    }
    visible: what !== null
    height: col.implicitHeight + 20
    radius: Theme.round(12)
    color: Qt.alpha(Theme.mix(Theme.base, Theme.text, 0.1), 1)
    border.width: 1
    border.color: Qt.alpha(Theme.accent, 0.5)

    // Clicks do not reach what lies behind.
    MouseArea { anchors.fill: parent; hoverEnabled: true }
    Column {
        id: col
        x: 12; y: 10
        width: parent.width - 24
        spacing: 8
        Text {
            width: parent.width - 28
            text: m.title.replace(/\s+/g, " ").slice(0, 200)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 11
        }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: m.fitting
                delegate: TextButton {
                    required property var modelData
                    icon: modelData.icon
                    text: modelData.name
                    onClicked: {
                        actions.run(modelData.id, m.what);
                        m.what = null;
                    }
                }
            }
            Text {
                visible: m.fitting.length === 0
                text: i18n.tr("act.noneFit")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }
    IconButton {
        anchors.right: parent.right
        anchors.rightMargin: 4
        y: 4
        icon: "close"; size: 24; iconSize: 11; tint: Theme.dim
        onClicked: m.what = null
    }
}
