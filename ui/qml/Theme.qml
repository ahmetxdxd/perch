import QtQuick

QtObject {
    id: t
    property string name: "glass"
    // Accent colour: "theme" = the theme's own, "system" = the desktop's, "custom" = accentCustom
    property string accentMode: "theme"
    property color accentCustom: "#d97757"
    readonly property SystemPalette sysPal: SystemPalette { colorGroup: SystemPalette.Active }
    readonly property bool accentOverride: accentMode === "system" || accentMode === "custom"

    // glass: more transparent if the compositor blurs, otherwise almost opaque
    readonly property bool blurOn: name === "glass" && windowHelper.blurAvailable

    readonly property var palettes: ({
        glass:    { bg: t.blurOn ? "#c20b0b0d" : "#f50b0b0d", border: "#1fffffff", bw: 1, radius: 24,
                    text: "#f4f4f5", dim: "#9a9aa2", accent: "#e08a6a", chip: "#17ffffff", hover: "#2affffff", font: "Sans Serif" },
        pixel:    { bg: "#1b1530", border: "#8f7cff", bw: 2, radius: 0,
                    text: "#f5f0ff", dim: "#a79cd6", accent: "#ffd23f", chip: "#33000000", hover: "#408f7cff", font: "Monospace" },
        minimal:  { bg: "#000000", border: "#00000000", bw: 0, radius: 22,
                    text: "#ffffff", dim: "#8e8e93", accent: "#ffffff", chip: "#1cffffff", hover: "#30ffffff", font: "Sans Serif" },
        terminal: { bg: "#020a02", border: "#1f8f3f", bw: 1, radius: 4,
                    text: "#33ff66", dim: "#24a84a", accent: "#33ff66", chip: "#1a33ff66", hover: "#3033ff66", font: "Monospace" }
    })
    readonly property var cur: palettes[name] || palettes.glass
    readonly property bool pixel: name === "pixel"

    readonly property color bg: cur.bg
    readonly property color border: !accentOverride ? cur.border
                                  : name === "glass" ? Qt.alpha(accent, 0.55) : accent
    readonly property int borderWidth: accentOverride ? Math.max(1, cur.bw) : cur.bw
    readonly property int radius: cur.radius
    readonly property color text: cur.text
    readonly property color dim: cur.dim
    readonly property color accent: accentMode === "system" ? sysPal.highlight
                                  : accentMode === "custom" ? accentCustom : cur.accent
    readonly property color accentText: contrast(accent)
    readonly property color chip: cur.chip
    readonly property color chipHover: cur.hover
    readonly property string font: cur.font
    readonly property string mono: "Monospace"
    readonly property color danger: "#ff6b6b"
    readonly property color warn: "#ffd23f"
    readonly property color ok: "#4cd964"

    // Readable text on a colour
    function contrast(c) { return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.6 ? "#111111" : "#ffffff"; }
    // Corner radius in the style of the theme
    function round(r) { return pixel ? 0 : name === "terminal" ? Math.min(r, 3) : r; }
    function stateColor(st) {
        return st === "error" ? danger : st === "waiting" ? warn : st === "done" ? ok : dim;
    }

    readonly property var agentColors: ({
        claude: "#d97757", opencode: "#4f8cff", hermes: "#a86bff", ollama: "#f1e7d0",
        antigravity: "#2ec4b6", codex: "#7fd1b9", gemini: "#8ab4f8", aider: "#f5c542",
        cursor: "#c7c7cc", copilot: "#b392f0", amp: "#ff8fab"
    })
    readonly property var agentNames: ({ opencode: "OpenCode", ollama: "Ollama" })
    function agentColor(agent) { return settings.agentColors[agent] || agentColors[agent] || "#9aa0a6"; }
    function agentName(agent) {
        return agentNames[agent] || (agent === "" ? "" : agent[0].toUpperCase() + agent.slice(1));
    }
}
