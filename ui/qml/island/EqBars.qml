import QtQuick

// Small moving bars, waves or dots while music plays.
Row {
    id: eq
    required property color barColor
    property bool active: false
    property int count: settings.barCount
    property string style: settings.barStyle
    spacing: style === "wave" ? 1 : 2
    height: 14

    Repeater {
        model: eq.count
        Item {
            id: slot
            required property int index
            property real level: 0.3
            width: eq.style === "dots" ? 4 : eq.style === "wave" ? 2 : 3
            height: eq.height
            Rectangle {
                readonly property real h: eq.style === "dots" ? 4 : Math.max(2, slot.level * slot.height)
                width: parent.width
                height: h
                y: eq.style === "bars" ? slot.height - h
                 : eq.style === "dots" ? (slot.height - h) * (1 - slot.level) : (slot.height - h) / 2
                radius: eq.style === "bars" ? 0 : width / 2
                color: eq.barColor
            }
            SequentialAnimation on level {
                running: eq.active
                loops: Animation.Infinite
                NumberAnimation { to: eq.style === "wave" ? 0.55 + 0.45 * Math.sin(slot.index * 1.3) : 1; duration: 260 + (slot.index * 97) % 240; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.2; duration: 260 + (slot.index * 71) % 260; easing.type: Easing.InOutSine }
                onRunningChanged: if (!running) slot.level = 0.3
            }
        }
    }
}
