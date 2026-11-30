import QtQuick

// Colours to choose from, and a field for any other. "" stands for the theme's own colour.
Flow {
    id: r
    required property var theme
    property string current: ""
    property bool allowNone: true
    property var colors: ["#0b0b0d", "#1b1530", "#12233d", "#12302a", "#3a1520", "#f7f3ea", "#ffffff",
                          "#d97757", "#ff6b6b", "#ff9f43", "#ffd23f", "#4cd964", "#2ec4b6", "#4f8cff", "#a86bff", "#ff5fa2"]
    signal picked(string color)
    spacing: 7

    Rectangle {
        visible: r.allowNone
        width: none.implicitWidth + 18; height: 24
        radius: r.theme.round(12)
        color: r.current === "" ? r.theme.accent : r.theme.chip
        Text { id: none; anchors.centerIn: parent; text: i18n.tr("set.asTheme"); color: r.current === "" ? r.theme.accentText : r.theme.text; font.family: r.theme.font; font.pixelSize: 11 }
        TapHandler { onTapped: r.picked("") }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }
    Repeater {
        model: r.colors
        Rectangle {
            required property string modelData
            readonly property bool on: r.current.toLowerCase() === modelData
            width: 24; height: 24
            radius: r.theme.round(12)
            color: modelData
            border.width: on ? 3 : 1
            border.color: on ? r.theme.text : Qt.alpha(r.theme.text, 0.25)
            TapHandler { onTapped: r.picked(parent.modelData) }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }
    Field {
        id: hex
        theme: r.theme
        width: 92; height: 24
        text: r.current
        placeholder: "#rrggbb"
        input.maximumLength: 9
        input.onEditingFinished: { r.picked(text); text = Qt.binding(() => r.current); }
        onAccepted: input.focus = false
    }
}
