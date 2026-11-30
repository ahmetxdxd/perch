import QtQuick

// Small moving things behind the interface.
Item {
    id: fx
    required property var theme
    property string kind: "none"
    property bool running: false
    // "live" follows the weather, the music and the time of day.
    readonly property string now: {
        if (kind !== "live") return kind;
        if (weather.ok && (weather.kind === 6 || weather.kind === 8)) return "snow";
        if (weather.ok && (weather.kind === 4 || weather.kind === 5 || weather.kind === 7 || weather.kind === 9)) return "rain";
        if (mpris.playing) return "bubbles";
        var h = new Date().getHours();
        return h >= 20 || h < 6 ? "stars" : "aurora";
    }
    readonly property bool particles: now !== "none" && now !== "aurora"

    // ---- aurora: wide bands of light ----
    Repeater {
        model: fx.now === "aurora" ? 3 : 0
        Rectangle {
            id: band
            required property int index
            readonly property color tint: [fx.theme.accent, Qt.rgba(fx.theme.accent.b, fx.theme.accent.r, fx.theme.accent.g, 1), Qt.rgba(fx.theme.accent.g, fx.theme.accent.b, fx.theme.accent.r, 1)][index]
            width: fx.width * 0.9; height: fx.height * 2
            y: -fx.height / 2
            rotation: 18
            opacity: 0.22
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: band.tint }
                GradientStop { position: 1; color: "transparent" }
            }
            SequentialAnimation on x {
                running: fx.running
                loops: Animation.Infinite
                NumberAnimation { from: -fx.width * 0.5 + band.index * fx.width * 0.25; to: fx.width * 0.5; duration: 9000 + band.index * 2600; easing.type: Easing.InOutSine }
                NumberAnimation { to: -fx.width * 0.5 + band.index * fx.width * 0.25; duration: 9000 + band.index * 2600; easing.type: Easing.InOutSine }
            }
        }
    }

    // ---- everything else: many small parts, each in its own rhythm ----
    Repeater {
        model: fx.particles ? settings.effectAmount : 0
        Rectangle {
            id: p
            required property int index
            readonly property string k: fx.now
            readonly property real seed: Math.random()
            readonly property real seed2: Math.random()
            readonly property bool up: k === "bubbles" || k === "embers"
            readonly property real big: k === "bubbles" ? 4 + seed * 9 : k === "rain" ? 1.5 : k === "stars" ? 1.5 + seed * 2 : 2 + seed * 3
            property real phase: 0
            x: seed2 * fx.width + (k === "snow" || k === "embers" ? Math.sin((phase + seed) * 6.28 * 2) * 8 : 0)
            y: k === "stars" ? seed * fx.height
             : up ? fx.height + 14 - phase * (fx.height + 28) : phase * (fx.height + 28) - 14
            width: big
            height: k === "rain" ? 9 + seed * 6 : big
            radius: fx.theme.pixel ? 0 : width / 2
            color: k === "bubbles" ? "transparent" : k === "embers" ? Qt.hsla(0.03 + seed * 0.08, 1, 0.6, 1) : k === "rain" ? "#8fb7e8" : fx.theme.light ? fx.theme.dim : "white"
            border.width: k === "bubbles" ? 1 : 0
            border.color: fx.theme.accent
            opacity: k === "stars" ? 0.15 + 0.65 * Math.abs(Math.sin((phase + seed) * 3.14)) : k === "embers" ? 0.7 * (1 - phase) : k === "rain" ? 0.35 : 0.5
            NumberAnimation on phase {
                running: fx.running
                from: 0; to: 1
                loops: Animation.Infinite
                duration: p.k === "rain" ? 700 + p.seed * 500 : p.k === "snow" ? 6000 + p.seed * 6000 : 3500 + p.seed * 4500
                // Everybody starts somewhere else.
                Component.onCompleted: p.phase = p.seed2
            }
        }
    }
}
