import QtQuick

// Small animation (36 × 16) of what an agent does: bouncing dots (thinking), moving bars
// (working), a pulsing ring (waiting), a shaking cross (error), a tick with confetti
// (done) and slowly breathing dots (idle).
Item {
    id: an
    required property string st
    required property color col
    width: 36; height: 16
    // Only runs while visible.
    readonly property bool live: visible && width > 0

    // ---- thinking ----
    Row {
        visible: an.st === "thinking"
        anchors.centerIn: parent
        spacing: 4
        Repeater {
            model: 3
            Rectangle {
                required property int index
                width: 6; height: 6; radius: 3
                color: an.col
                SequentialAnimation on y {
                    running: an.live && an.st === "thinking"
                    loops: Animation.Infinite
                    PauseAnimation { duration: index * 130 }
                    NumberAnimation { to: -4; duration: 190; easing.type: Easing.OutQuad }
                    NumberAnimation { to: 0; duration: 190; easing.type: Easing.InQuad }
                    PauseAnimation { duration: (2 - index) * 130 }
                    onRunningChanged: if (!running) y = 0
                }
            }
        }
    }

    // ---- working ----
    Row {
        visible: an.st === "tool"
        anchors.centerIn: parent
        spacing: 3
        height: 14
        Repeater {
            model: 5
            Rectangle {
                required property int index
                width: 3; height: 4
                anchors.bottom: parent.bottom
                color: an.col
                SequentialAnimation on height {
                    running: an.live && an.st === "tool"
                    loops: Animation.Infinite
                    NumberAnimation { to: 13; duration: 170 + index * 45 }
                    NumberAnimation { to: 3; duration: 150 + index * 55 }
                    onRunningChanged: if (!running) height = 4
                }
            }
        }
    }

    // ---- waiting ----
    Item {
        visible: an.st === "waiting"
        anchors.centerIn: parent
        width: 14; height: 14
        Rectangle {
            id: ring
            anchors.fill: parent
            radius: 7
            color: "transparent"
            border.width: 2
            border.color: "#ffd23f"
            SequentialAnimation on scale {
                running: an.live && an.st === "waiting"
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 2.1; duration: 900; easing.type: Easing.OutQuad }
            }
            SequentialAnimation on opacity {
                running: an.live && an.st === "waiting"
                loops: Animation.Infinite
                NumberAnimation { from: 0.9; to: 0; duration: 900; easing.type: Easing.OutQuad }
            }
        }
        Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: "#ffd23f" }
    }

    // ---- error ----
    Text {
        id: cross
        visible: an.st === "error"
        anchors.centerIn: parent
        text: "✕"
        color: "#ff6b6b"
        font.pixelSize: 15
        font.bold: true
        SequentialAnimation on anchors.horizontalCenterOffset {
            running: an.live && an.st === "error"
            loops: Animation.Infinite
            NumberAnimation { to: -2; duration: 60 }
            NumberAnimation { to: 2; duration: 60 }
            NumberAnimation { to: -2; duration: 60 }
            NumberAnimation { to: 0; duration: 60 }
            PauseAnimation { duration: 1400 }
            onRunningChanged: if (!running) cross.anchors.horizontalCenterOffset = 0
        }
    }

    // ---- done ----
    Item {
        id: doneBox
        visible: an.st === "done"
        anchors.centerIn: parent
        width: 16; height: 16
        property real t: 1
        Text {
            anchors.centerIn: parent
            text: "✓"
            color: "#4cd964"
            font.pixelSize: 15
            font.bold: true
            scale: 0.6 + 0.4 * Math.min(1, doneBox.t * 3)
        }
        Repeater {
            model: 10
            Rectangle {
                required property int index
                readonly property real ang: index * 0.628 + 0.3
                readonly property real dist: 12 + (index % 3) * 6
                width: 3; height: 3
                radius: an.st === "done" ? 1.5 : 0
                x: doneBox.width / 2 - 1.5 + Math.cos(ang) * dist * doneBox.t
                y: doneBox.height / 2 - 1.5 + Math.sin(ang) * dist * doneBox.t + 6 * doneBox.t * doneBox.t
                color: ["#4cd964", "#ffd23f", "#ff6b6b", "#4f8cff", "#a86bff"][index % 5]
                opacity: doneBox.t >= 1 ? 0 : 1 - doneBox.t
            }
        }
        NumberAnimation { id: burst; target: doneBox; property: "t"; from: 0; to: 1; duration: 900; easing.type: Easing.OutCubic }
    }
    onStChanged: if (st === "done") burst.restart()
    Component.onCompleted: if (st === "done") burst.restart()

    // ---- idle ----
    Row {
        visible: an.st === "idle" || an.st === ""
        anchors.centerIn: parent
        spacing: 4
        opacity: 0.45
        Repeater {
            model: 3
            Rectangle { width: 4; height: 4; radius: 2; color: an.col }
        }
        SequentialAnimation on opacity {
            running: an.live && (an.st === "idle" || an.st === "")
            loops: Animation.Infinite
            NumberAnimation { to: 0.8; duration: 1400; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.35; duration: 1400; easing.type: Easing.InOutSine }
        }
    }
}
