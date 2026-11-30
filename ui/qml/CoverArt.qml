import QtQuick
import QtQuick.Effects

// The cover of the song: square, round, or as a record that turns.
Item {
    id: c
    required property var theme
    property string style: settings.coverStyle
    property string source: mpris.artUrl
    readonly property bool disc: style !== "square"
    readonly property bool ready: art.status === Image.Ready

    Rectangle {
        anchors.fill: parent
        radius: c.disc ? width / 2 : c.theme.round(Math.min(14, width / 5))
        color: c.style === "vinyl" ? "#101012" : c.theme.chip
    }
    Item {
        id: turn
        anchors.fill: parent
        RotationAnimation on rotation {
            running: c.visible && c.style === "vinyl" && !c.theme.still
            paused: running && !mpris.playing
            from: 0; to: 360
            duration: 6000
            loops: Animation.Infinite
        }
        // Grooves
        Repeater {
            model: c.style === "vinyl" ? 3 : 0
            Rectangle {
                required property int index
                anchors.centerIn: parent
                width: turn.width * (0.94 - index * 0.1); height: width
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: "#22ffffff"
            }
        }
        Item {
            id: pic
            anchors.centerIn: parent
            width: c.style === "vinyl" ? parent.width * 0.62 : parent.width
            height: width
            Image {
                id: art
                anchors.fill: parent
                source: c.source
                sourceSize: Qt.size(Math.round(c.width * 2), Math.round(c.width * 2))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: !c.theme.pixel
                visible: false
            }
            Rectangle {
                id: cut
                anchors.fill: parent
                radius: c.disc ? width / 2 : c.theme.round(Math.min(14, c.width / 5))
                layer.enabled: true
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                visible: c.ready
                source: art
                maskEnabled: true
                maskSource: cut
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }
        Rectangle {
            visible: c.style === "vinyl"
            anchors.centerIn: parent
            width: Math.max(3, parent.width * 0.06); height: width
            radius: width / 2
            color: c.theme.base
        }
    }
    Icon { anchors.centerIn: parent; visible: !c.ready; name: "media"; size: Math.min(40, c.width * 0.45); color: c.theme.dim }
}
