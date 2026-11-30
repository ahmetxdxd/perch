import QtQuick

// An agent's character. The outer item has a fixed size and can be anchored; bouncing
// happens on the inner `body`, so that anchors do not fight the animations.
//
// Its look comes from the settings. If the user gave an agent its own image, the image
// replaces the drawn face; the animations stay.
Item {
    id: chr
    required property var theme
    required property string agent
    required property string agentState
    width: 22; height: 18

    readonly property bool busy: agentState === "thinking" || agentState === "tool"
    readonly property string look: settings.avatarStyle
    readonly property string imagePath: settings.avatarImages[agent] || ""
    readonly property bool hasImage: img.status === Image.Ready
    readonly property color skin: theme.agentColor(agent)
    readonly property bool music: settings.showMedia && mpris.playing
    readonly property string outfit: {
        if (settings.outfit !== "auto") return settings.outfit;
        if (music) return "headphones";
        var d = new Date();
        if (d.getMonth() === 0 && d.getDate() === 1) return "party";
        return d.getMonth() === 11 ? "beanie" : "none";
    }
    property bool blinking: false

    // The eyes follow the cursor, as far as the compositor tells where it is.
    readonly property point center: {
        var _ = cursor.localX + cursor.localY;  // update with the cursor
        return chr.mapToItem(null, width / 2, height / 2);
    }
    readonly property real lookX: cursor.active ? Math.max(-1, Math.min(1, (cursor.localX - center.x) / 60)) * 2 : 0
    readonly property real lookY: cursor.active ? Math.max(-1, Math.min(1, (cursor.localY - center.y) / 60)) * 1.5 : 0

    // Every character blinks in its own rhythm.
    Timer {
        interval: 2500 + Math.random() * 3500
        running: chr.visible && !chr.hasImage
        repeat: true
        onTriggered: {
            interval = 2500 + Math.random() * 3500;
            chr.blinking = true;
            blinkEnd.restart();
        }
    }
    Timer { id: blinkEnd; interval: 110; onTriggered: chr.blinking = false }

    Item {
        id: body
        width: parent.width; height: parent.height
        opacity: chr.agentState === "idle" && !chr.music ? 0.7 : 1.0
        Behavior on opacity { NumberAnimation { duration: 200 } }

        // ---- drawn face ----
        Item {
            id: face
            anchors.fill: parent
            visible: !chr.hasImage

            Repeater {
                model: chr.look === "cat" ? 2 : 0
                Rectangle {
                    required property int index
                    width: 7; height: 7
                    x: index === 0 ? 2 : chr.width - 9
                    y: -2
                    rotation: 45
                    antialiasing: true
                    color: chr.skin
                }
            }
            Rectangle {
                id: head
                width: parent.width
                height: chr.look === "blob" ? parent.height - 2 : parent.height
                antialiasing: true
                color: chr.skin
                radius: chr.look === "round" || chr.look === "blob" ? height / 2
                      : chr.look === "cat" ? 7
                      : chr.theme.pixel ? 0 : 5
            }
            // Blob: flat bottom and two small feet
            Rectangle {
                visible: chr.look === "blob"
                y: head.height / 2; width: parent.width; height: head.height / 2
                color: chr.skin
                radius: 2
            }
            Repeater {
                model: chr.look === "blob" ? 2 : 0
                Rectangle {
                    required property int index
                    x: index === 0 ? 4 : chr.width - 9
                    y: head.height - 1
                    width: 5; height: 3; radius: 1.5
                    color: chr.skin
                }
            }
            // Eyes
            Repeater {
                model: 2
                Rectangle {
                    required property int index
                    x: 3.5 + index * 10 + chr.lookX
                    y: 6.5 + chr.lookY + (5 - height) / 2
                    width: 5
                    height: chr.blinking ? 1 : 5
                    radius: 2.5
                    color: chr.agentState === "error" ? "#b3001b" : "#1a1a1a"
                    Behavior on height { NumberAnimation { duration: 90 } }
                    Behavior on x { NumberAnimation { duration: 70 } }
                    Behavior on y { NumberAnimation { duration: 70 } }
                }
            }
        }

        // ---- the user's image ----
        Image {
            id: img
            anchors.centerIn: parent
            width: parent.height + 2; height: parent.height + 2
            source: chr.imagePath !== "" ? "file://" + encodeURI(chr.imagePath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
            sourceSize: Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
            visible: chr.hasImage
        }
        // Images have no eyes; a red frame shows the error state.
        Rectangle {
            visible: chr.hasImage && chr.agentState === "error"
            anchors.fill: img
            color: "transparent"
            radius: 4
            border.width: 2
            border.color: chr.theme.danger
        }

        // ---- outfits ----
        Item {
            visible: chr.outfit === "beanie"
            Rectangle { x: 2; y: -4; width: 18; height: 7; radius: chr.theme.pixel ? 0 : 5; color: "#3b6ea8"; antialiasing: true }
            Rectangle { x: 0; y: 1; width: 22; height: 3; radius: chr.theme.pixel ? 0 : 1.5; color: "#e9eef5"; antialiasing: true }
            Rectangle { x: 9; y: -7; width: 4; height: 4; radius: chr.theme.pixel ? 0 : 2; color: "#e9eef5"; antialiasing: true }
        }
        Item {
            visible: chr.outfit === "cap"
            Rectangle { x: 3; y: -3; width: 16; height: 6; radius: chr.theme.pixel ? 0 : 4; color: "#2f9e6e"; antialiasing: true }
            Rectangle { x: 13; y: 1; width: 12; height: 2; radius: 1; color: "#247a55"; antialiasing: true }
        }
        Item {
            visible: chr.outfit === "crown"
            Rectangle { x: 4; y: -2; width: 14; height: 4; color: "#f5c542" }
            Repeater {
                model: 3
                Rectangle { required property int index; x: 4 + index * 5; y: -5; width: 4; height: 4; color: "#f5c542" }
            }
            Rectangle { x: 10; y: -1; width: 2; height: 2; color: "#e5484d" }
        }
        Item {
            visible: chr.outfit === "party"
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    x: 7 + index; y: 0 - index * 2; width: 8 - index * 2; height: 2
                    color: index % 2 ? "#ffd23f" : "#ff5fa2"
                }
            }
            Rectangle { x: 9.5; y: -9; width: 3; height: 3; radius: 1.5; color: "#4f8cff" }
        }
        Item {
            visible: chr.outfit === "bow"
            Rectangle { x: 6; y: -3; width: 5; height: 5; rotation: 45; color: "#ff5fa2"; antialiasing: true }
            Rectangle { x: 11; y: -3; width: 5; height: 5; rotation: 45; color: "#ff5fa2"; antialiasing: true }
            Rectangle { x: 9.5; y: -2; width: 3; height: 3; radius: 1.5; color: "#c9447f" }
        }
        Item {
            visible: chr.outfit === "headphones"
            Item {
                x: -1; y: -4; width: 24; height: 10
                clip: true
                Rectangle { width: 24; height: 24; radius: chr.theme.pixel ? 0 : 11; color: "transparent"; border.width: 2; border.color: "#55555c"; antialiasing: true }
            }
            Rectangle { x: -3; y: 5; width: 4; height: 9; radius: chr.theme.pixel ? 0 : 2; color: "#55555c"; antialiasing: true }
            Rectangle { x: 21; y: 5; width: 4; height: 9; radius: chr.theme.pixel ? 0 : 2; color: "#55555c"; antialiasing: true }
        }

        // Bounces while working ...
        SequentialAnimation on y {
            running: chr.visible && chr.busy
            loops: Animation.Infinite
            NumberAnimation { to: -3; duration: 220; easing.type: Easing.OutQuad }
            NumberAnimation { to: 0; duration: 220; easing.type: Easing.InQuad }
            onRunningChanged: if (!running) body.y = 0
        }
        // ... and sways to the music otherwise.
        SequentialAnimation on rotation {
            running: chr.visible && chr.music && !chr.busy && chr.agentState !== "waiting" && chr.agentState !== "error"
            loops: Animation.Infinite
            NumberAnimation { to: 7; duration: 320; easing.type: Easing.InOutSine }
            NumberAnimation { to: -7; duration: 640; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: 320; easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) body.rotation = 0
        }
    }

    // A pulsing badge while the user is needed, a green one when done
    Rectangle {
        id: badge
        visible: chr.agentState === "waiting" || chr.agentState === "done"
        x: parent.width - 6; y: -4; width: 9; height: 9
        radius: chr.theme.pixel ? 0 : 5
        antialiasing: true
        color: chr.theme.stateColor(chr.agentState)
        SequentialAnimation on scale {
            running: chr.visible && chr.agentState === "waiting"
            loops: Animation.Infinite
            NumberAnimation { to: 1.35; duration: 450; easing.type: Easing.OutQuad }
            NumberAnimation { to: 1.0; duration: 450; easing.type: Easing.InQuad }
            onRunningChanged: if (!running) badge.scale = 1
        }
    }
}
