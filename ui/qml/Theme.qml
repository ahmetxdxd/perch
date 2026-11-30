pragma Singleton
import QtQuick

// The colours, shapes and speeds of the interface: a theme, changed by the user's own choices.
QtObject {
    id: t
    readonly property string name: settings.theme
    // Accent colour: "theme" = the theme's own, "system" = the desktop's, "cover" = from the
    // cover of the song that plays, "custom" = accentCustom
    readonly property string accentMode: settings.accentMode
    readonly property color accentCustom: settings.accentColor
    readonly property SystemPalette sysPal: SystemPalette { colorGroup: SystemPalette.Active }
    readonly property bool coverOn: cover.ok && mpris.available
    readonly property bool accentOverride: accentMode === "system" || accentMode === "custom" || (accentMode === "cover" && coverOn)

    readonly property var palettes: ({
        glass:    { bg: "#0b0b0d", a: 0.96, glass: 0.76, border: "#1fffffff", bw: 1, radius: 24,
                    text: "#f4f4f5", dim: "#9a9aa2", accent: "#e08a6a", font: "Sans Serif" },
        pixel:    { bg: "#1b1530", a: 1, border: "#8f7cff", bw: 2, radius: 0,
                    text: "#f5f0ff", dim: "#a79cd6", accent: "#ffd23f", chip: "#33000000", hover: "#408f7cff", font: "Monospace" },
        minimal:  { bg: "#000000", a: 1, border: "#00000000", bw: 0, radius: 22,
                    text: "#ffffff", dim: "#8e8e93", accent: "#ffffff", font: "Sans Serif" },
        terminal: { bg: "#020a02", a: 1, border: "#1f8f3f", bw: 1, radius: 4,
                    text: "#33ff66", dim: "#24a84a", accent: "#33ff66", chip: "#1a33ff66", hover: "#3033ff66", font: "Monospace" },
        midnight: { bg: "#0d1526", a: 1, border: "#22406a", bw: 1, radius: 20,
                    text: "#e8eefb", dim: "#8b9cc0", accent: "#6ea8ff", font: "Sans Serif" },
        frost:    { bg: "#1f2a33", a: 0.97, glass: 0.7, border: "#33cfe8ff", bw: 1, radius: 18,
                    text: "#eaf4fa", dim: "#9db4c2", accent: "#8fd6e8", font: "Sans Serif" },
        candy:    { bg: "#2a1530", a: 1, border: "#5aff8ad8", bw: 1, radius: 28,
                    text: "#fff0fa", dim: "#d0a3c6", accent: "#ff8ad8", font: "Sans Serif" },
        paper:    { bg: "#f7f3ea", a: 1, border: "#22000000", bw: 1, radius: 20,
                    text: "#26221b", dim: "#7b7364", accent: "#c2542d", font: "Sans Serif" },
        desktop:  { bg: String(sysPal.window), a: 0.98, glass: 0.82, border: String(Qt.alpha(sysPal.windowText, 0.15)), bw: 1, radius: 14,
                    text: String(sysPal.windowText), dim: String(mix(sysPal.windowText, sysPal.window, 0.4)), accent: String(sysPal.highlight), font: "" }
    })
    readonly property var cur: palettes[name] || palettes.glass
    readonly property bool pixel: name === "pixel"

    // ---- background ----
    readonly property bool covered: settings.fill === "cover" && coverOn
    readonly property color base: covered ? cover.back : settings.backColor !== "" ? settings.backColor : cur.bg
    readonly property bool canBlur: settings.blur && windowHelper.blurAvailable
    readonly property real alpha: settings.opacity >= 0 ? settings.opacity / 100
                                : canBlur && cur.glass !== undefined ? cur.glass : cur.a
    readonly property color bg: Qt.alpha(base, alpha)
    readonly property bool blurOn: canBlur && alpha < 0.97
    readonly property bool light: luma(base) > 0.55

    // ---- text ----
    // If the background was changed, the text has to stay readable on it.
    readonly property bool flipped: settings.textColor === "" && Math.abs(luma(base) - luma(Qt.color(cur.text))) < 0.3
    readonly property color text: settings.textColor !== "" ? settings.textColor
                                : flipped ? (light ? "#1c1a17" : "#f4f4f5") : cur.text
    readonly property color dim: settings.textColor !== "" || flipped ? mix(text, base, 0.4) : cur.dim
    readonly property color chip: cur.chip !== undefined && !flipped && !light ? cur.chip : Qt.alpha(text, 0.09)
    readonly property color chipHover: cur.hover !== undefined && !flipped && !light ? cur.hover : Qt.alpha(text, 0.16)

    // ---- border and corners ----
    readonly property color border: settings.borderColor !== "" ? settings.borderColor
                                  : !accentOverride ? cur.border
                                  : name === "glass" || name === "frost" ? Qt.alpha(accent, 0.55) : accent
    readonly property int borderWidth: settings.borderWidth >= 0 ? settings.borderWidth
                                     : accentOverride ? Math.max(1, cur.bw) : cur.bw
    readonly property int radius: settings.radius >= 0 ? settings.radius : cur.radius

    readonly property color accent: accentMode === "system" ? sysPal.highlight
                                  : accentMode === "cover" && coverOn ? cover.accent
                                  : accentMode === "custom" ? accentCustom : cur.accent
    readonly property color accentText: contrast(accent)
    readonly property string font: settings.fontFamily !== "" ? settings.fontFamily : cur.font !== "" ? cur.font : Qt.application.font.family
    readonly property string mono: "Monospace"
    readonly property color danger: light ? "#c62f36" : "#ff6b6b"
    readonly property color warn: light ? "#a66a00" : "#ffd23f"
    readonly property color ok: light ? "#1d8a3a" : "#4cd964"

    // ---- motion ----
    readonly property bool still: settings.motion === "off"
    readonly property real spring: ({ calm: 2.2, normal: 4.2, fast: 8, bouncy: 4.6 })[settings.motion] || 4.2
    readonly property real damping: ({ calm: 0.5, normal: 0.38, fast: 0.6, bouncy: 0.2 })[settings.motion] || 0.38
    // A duration at the user's speed
    function ms(n) { return Math.round(n * (({ off: 0, calm: 1.6, fast: 0.6 })[settings.motion] ?? 1)); }

    function luma(c) { return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b; }
    function mix(a, b, f) { return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1); }
    // Readable text on a colour
    function contrast(c) { return luma(c) > 0.6 ? "#111111" : "#ffffff"; }
    // Seconds as minutes and seconds
    function duration(sec) {
        var m = Math.floor(sec / 60), s = sec % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }
    // Corner radius in the style of the theme
    function round(r) { return pixel ? 0 : name === "terminal" ? Math.min(r, 3) : settings.radius >= 0 && settings.radius < 8 ? Math.min(r, settings.radius) : r; }
    function stateColor(st) {
        return st === "error" ? danger : st === "waiting" ? warn : st === "done" ? ok : dim;
    }

    readonly property var agentColors: ({
        claude: "#d97757", opencode: "#4f8cff", hermes: "#a86bff", ollama: "#f1e7d0",
        antigravity: "#2ec4b6", codex: "#7fd1b9", gemini: "#8ab4f8", aider: "#f5c542",
        cursor: "#c7c7cc", copilot: "#b392f0", amp: "#ff8fab"
    })
    readonly property var agentNames: ({ opencode: "OpenCode", ollama: "Ollama" })
    // The one that is home while no agent runs has no name; its colour is kept as "mascot".
    function agentColor(agent) { return settings.agentColors[agent || "mascot"] || agentColors[agent] || "#9aa0a6"; }
    function agentName(agent) {
        return agentNames[agent] || (agent === "" ? "" : agent[0].toUpperCase() + agent.slice(1));
    }
}
