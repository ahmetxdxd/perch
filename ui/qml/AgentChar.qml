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
    readonly property bool music: settings.showMedia && settings.dance && mpris.playing
    readonly property bool asleep: agentState === "idle" && sleepy && !music
    property bool sleepy: false
    readonly property string outfit: {
        if (settings.outfit !== "auto") return settings.outfit;
        if (music) return "headphones";
        var d = new Date(), m = d.getMonth() + 1, day = d.getDate();
        if ((m === 1 && day === 1) || (m === 12 && day === 31)) return "party";
        if (m === 12 && day >= 20) return "santa";
        if (m === 10 && day >= 25) return "witch";
        if (m === 4 || m === 5) return "flower";
        if (m === 7 || m === 8) return "glasses";
        return m === 12 || m <= 2 ? "beanie" : "none";
    }
    property bool blinking: false

    // The eyes follow the cursor, as far as the compositor tells where it is.
    readonly property point center: {
        var _ = cursor.localX + cursor.localY;  // update with the cursor
        return chr.mapToItem(null, width / 2, height / 2);
    }
    readonly property real lookX: cursor.active && settings.followCursor && !asleep ? Math.max(-1, Math.min(1, (cursor.localX - center.x) / 60)) * 2 : 0
    readonly property real lookY: cursor.active && settings.followCursor && !asleep ? Math.max(-1, Math.min(1, (cursor.localY - center.y) / 60)) * 1.5 : 0

    // Every character blinks in its own rhythm.
    Timer {
        interval: 2500 + Math.random() * 3500
        running: chr.visible && !chr.hasImage && settings.blink
        repeat: true
        onTriggered: {
            interval = 2500 + Math.random() * 3500;
            chr.blinking = true;
            blinkEnd.restart();
        }
    }
    // Falls asleep when nothing happens for a while.
    Timer {
        interval: Math.max(1, settings.sleepMinutes) * 60000
        running: settings.sleepMinutes > 0 && chr.agentState === "idle" && !chr.music && !chr.sleepy
        onTriggered: chr.sleepy = true
    }
    onAgentStateChanged: sleepy = false
    onMusicChanged: sleepy = false
    function wake() { sleepy = false; hop.restart(); }
    SequentialAnimation {
        id: hop
        NumberAnimation { target: body; property: "y"; to: -6; duration: 130; easing.type: Easing.OutQuad }
        NumberAnimation { target: body; property: "y"; to: 0; duration: 260; easing.type: Easing.OutBounce }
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
            // Long ears
            Repeater {
                model: chr.look === "bunny" ? 2 : 0
                Rectangle {
                    required property int index
                    width: 5; height: 12
                    x: index === 0 ? 4 : chr.width - 9
                    y: -8
                    rotation: index === 0 ? -8 : 8
                    radius: chr.theme.pixel ? 0 : 2.5
                    antialiasing: true
                    color: chr.skin
                    Rectangle { anchors.centerIn: parent; width: 2; height: 7; radius: 1; color: Qt.darker(chr.skin, 1.25) }
                }
            }
            // Round ears
            Repeater {
                model: chr.look === "bear" ? 2 : 0
                Rectangle {
                    required property int index
                    width: 8; height: 8; radius: chr.theme.pixel ? 0 : 4
                    x: index === 0 ? -1 : chr.width - 7
                    y: -3
                    antialiasing: true
                    color: chr.skin
                    Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Qt.darker(chr.skin, 1.25) }
                }
            }
            // Aerial
            Item {
                visible: chr.look === "robot"
                Rectangle { x: 10; y: -4; width: 2; height: 5; color: chr.skin }
                Rectangle { x: 9; y: -7; width: 4; height: 4; radius: chr.theme.pixel ? 0 : 2; color: chr.busy ? chr.theme.accent : chr.skin }
                Rectangle { x: -2; y: 6; width: 3; height: 6; color: Qt.darker(chr.skin, 1.2) }
                Rectangle { x: 21; y: 6; width: 3; height: 6; color: Qt.darker(chr.skin, 1.2) }
            }
            Rectangle {
                id: head
                width: parent.width
                height: chr.look === "blob" || chr.look === "ghost" ? parent.height - 2 : parent.height
                antialiasing: true
                color: chr.skin
                radius: chr.look === "round" || chr.look === "blob" || chr.look === "ghost" ? height / 2
                      : chr.look === "cat" || chr.look === "bunny" ? 7
                      : chr.look === "bear" ? 8
                      : chr.look === "robot" ? 2
                      : chr.theme.pixel ? 0 : 5
            }
            // Ghost: a wavy hem
            Repeater {
                model: chr.look === "ghost" ? 3 : 0
                Rectangle {
                    required property int index
                    x: index * 7.5; y: head.height / 2
                    width: 7; height: head.height / 2 + 3
                    radius: chr.theme.pixel ? 0 : 3
                    antialiasing: true
                    color: chr.skin
                }
            }
            // Blob: flat bottom and two small feet
            Rectangle {
                visible: chr.look === "blob" || chr.look === "ghost"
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
                    height: chr.blinking || chr.asleep ? 1 : 5
                    radius: 2.5
                    color: chr.agentState === "error" ? "#b3001b" : settings.eyeColor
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

        Item {
            visible: chr.outfit === "glasses"
            Rectangle { x: 1; y: 6; width: 9; height: 6; radius: chr.theme.pixel ? 0 : 2.5; color: "#14141a"; antialiasing: true }
            Rectangle { x: 12; y: 6; width: 9; height: 6; radius: chr.theme.pixel ? 0 : 2.5; color: "#14141a"; antialiasing: true }
            Rectangle { x: 9; y: 7; width: 4; height: 1.5; color: "#14141a" }
            Rectangle { x: 3; y: 7; width: 3; height: 1.5; color: "#66ffffff"; rotation: -25; antialiasing: true }
            Rectangle { x: 14; y: 7; width: 3; height: 1.5; color: "#66ffffff"; rotation: -25; antialiasing: true }
        }
        Rectangle { visible: chr.outfit === "halo"; x: 4; y: -7; width: 14; height: 5; radius: chr.theme.pixel ? 0 : 2.5; color: "transparent"; border.width: 1.5; border.color: "#ffe27a"; antialiasing: true }
        Item {
            visible: chr.outfit === "flower"
            x: 15; y: -3
            Repeater {
                model: 5
                Rectangle { required property int index; x: 2.5 * Math.cos(index * 1.257) ; y: 2.5 * Math.sin(index * 1.257); width: 4; height: 4; radius: 2; color: "#ff8ad8"; antialiasing: true }
            }
            Rectangle { x: 0.5; y: 0.5; width: 3; height: 3; radius: 1.5; color: "#ffd23f"; antialiasing: true }
        }
        Item {
            visible: chr.outfit === "santa"
            Rectangle { x: 3; y: -5; width: 15; height: 7; radius: chr.theme.pixel ? 0 : 4; color: "#d4303a"; antialiasing: true }
            Rectangle { x: 14; y: -5; width: 8; height: 4; radius: 2; rotation: 35; color: "#d4303a"; antialiasing: true }
            Rectangle { x: 20; y: -2; width: 4; height: 4; radius: chr.theme.pixel ? 0 : 2; color: "white"; antialiasing: true }
            Rectangle { x: 0; y: 1; width: 22; height: 3; radius: chr.theme.pixel ? 0 : 1.5; color: "white"; antialiasing: true }
        }
        Item {
            visible: chr.outfit === "witch"
            Repeater {
                model: 4
                Rectangle { required property int index; x: 6 + index * 1.5; y: -1 - index * 2.5; width: 10 - index * 2.4; height: 3; color: "#3a2a55"; antialiasing: true }
            }
            Rectangle { x: -2; y: 0; width: 26; height: 3; radius: chr.theme.pixel ? 0 : 1.5; color: "#3a2a55"; antialiasing: true }
            Rectangle { x: 6; y: -2; width: 10; height: 2; color: "#ff9f43" }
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

    // Asleep
    Text {
        visible: chr.asleep && !chr.theme.still
        x: chr.width - 2
        text: "z"
        color: chr.theme.dim
        font.family: chr.theme.font
        font.pixelSize: 9
        font.weight: Font.Bold
        NumberAnimation on y { running: chr.asleep && chr.visible; from: 0; to: -9; duration: 2200; loops: Animation.Infinite }
        NumberAnimation on opacity { running: chr.asleep && chr.visible; from: 0.9; to: 0; duration: 2200; loops: Animation.Infinite }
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
