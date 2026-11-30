import QtQuick

// All texts of the interface.
QtObject {
    function tr(key) { return table[key] !== undefined ? table[key] : key; }
    // A text with a number, with its own form for one
    function count(key, n) { return tr(n === 1 ? key + ".one" : key).replace("%1", n); }

    readonly property var table: ({
        "tab.home": "Home", "tab.agents": "Agents", "tab.ask": "Ask", "tab.media": "Media",
        "tab.tools": "Tools", "tab.focus": "Focus", "tab.system": "System", "tab.settings": "Settings",

        "part.agents": "Agents", "part.clock": "Clock", "part.focus": "Focus", "part.media": "Media",
        "part.weather": "Weather", "part.battery": "Battery", "part.system": "System",

        "state.idle": "idle", "state.thinking": "thinking", "state.tool": "working",
        "state.waiting": "needs you", "state.error": "error", "state.done": "done",
        "time.now": "now",

        "peek.waiting": "needs you", "peek.error": "ran into a problem", "peek.done": "is done",
        "peek.focusDone": "Focus round finished", "peek.breakDone": "Break is over",
        "peek.nudge": "Back to focus?", "peek.nudgeText": "That looks like %1.",

        "home.wifi": "Wi-Fi", "home.bluetooth": "Bluetooth", "home.off": "Off", "home.on": "On",
        "home.limits": "Claude limits", "home.five_hour": "5 hours", "home.seven_day": "7 days",
        "home.resets": "resets in %1",

        "agents.installed": "On this computer",
        "agents.none": "No agents running",
        "agents.nodaemon": "perchd is not running",
        "agents.hint": "Start an agent in a terminal and it shows up here.",
        "agents.connect": "Connect", "agents.disconnect": "Disconnect", "agents.connected": "connected",
        "agents.notConnected": "is running but not connected",
        "agent.tools": "%1 tools", "agent.tools.one": "1 tool",
        "agent.subagents": "%1 subagents", "agent.subagents.one": "1 subagent", "agent.session": "session %1",
        "agent.noactivity": "No activity yet",
        "agent.ask": "Send an instruction…",
        "agent.jump": "Show terminal", "agent.only": "Show only this one", "agent.dismiss": "Remove",
        "agent.installed": "installed", "agent.running": "running",
        "agent.terminalHint": "Answer in the terminal",
        "inbox.queued": "queued", "inbox.delivered": "delivered", "inbox.failed": "not delivered (needs tmux)",

        "ask.allow": "Allow", "ask.remember": "Allow this session", "ask.deny": "Deny",
        "ask.terminal": "In terminal", "ask.send": "Send answer", "ask.other": "Something else…",
        "ask.approve": "Approve plan", "ask.sendBack": "Send back", "ask.feedback": "What should change?",
        "ask.more": "%1 more waiting",

        "chat.placeholder": "Ask anything…",
        "chat.empty": "Ask your own command line agent. Nothing else is involved.",
        "chat.noAgent": "Install Claude Code, Codex, Gemini, OpenCode or Ollama to ask questions here.",
        "chat.folder": "Choose the folder the agent works in",
        "chat.thinking": "Thinking…",

        "media.none": "Nothing is playing",
        "lyrics.loading": "Looking for lyrics…", "lyrics.none": "No lyrics for this song",
        "lyrics.offline": "Could not reach lrclib.net",

        "tools.files": "Files", "tools.clipboard": "Clipboard", "tools.notes": "Note",
        "tools.dropHere": "Drop files here", "tools.filesHint": "Keep files at hand and drag them out again.",
        "tools.clipEmpty": "Copied texts appear here", "tools.clipOff": "Clipboard history is turned off",
        "tools.clipMissing": "Install wl-clipboard to keep a clipboard history",
        "tools.notePlaceholder": "Write something down…", "tools.clear": "Clear",

        "focus.start": "Start", "focus.pause": "Pause", "focus.resume": "Resume", "focus.stop": "Stop",
        "focus.break": "Break", "focus.focus": "Focus", "focus.minutes": "%1 min",
        "focus.rounds": "%1 rounds done", "focus.rounds.one": "1 round done", "focus.guard": "Speak up at distractions",
        "focus.words": "Words in window titles", "focus.ready": "Ready?",

        "sys.cpu": "CPU", "sys.ram": "Memory", "sys.disk": "Disk", "sys.net": "Network",
        "sys.temp": "Temperature", "sys.nosensor": "No sensor",
        "sys.none": "Pick what to show in Settings.",

        "wx.0": "Clear", "wx.1": "Partly cloudy", "wx.2": "Cloudy", "wx.3": "Fog", "wx.4": "Drizzle",
        "wx.5": "Rain", "wx.6": "Snow", "wx.7": "Showers", "wx.8": "Snow showers", "wx.9": "Thunderstorm",

        "sec.look": "Look", "sec.island": "Island", "sec.pages": "Pages", "sec.agents": "Agents", "sec.more": "More",

        "set.theme": "Theme", "set.accent": "Accent colour", "set.avatar": "Character", "set.outfit": "Outfit",
        "set.avatarImages": "Agent looks", "set.pickImage": "Image", "set.removeImage": "Remove",
        "set.islandOrder": "Order in the island", "set.dragHint": "Drag to reorder. The tabs above can be dragged too.",
        "set.floating": "Float below the edge", "set.autoHide": "Hide until needed",
        "set.hideFullscreen": "Hide in full screen", "set.screen": "Screen", "set.screenAuto": "Primary",
        "set.peeks": "Show briefly", "set.peekAgents": "Agent news", "set.peekMedia": "New song", "set.peekVolume": "Volume changes",
        "set.defaultTab": "Opens on", "set.widgets": "Show",
        "set.clock": "Clock", "set.media": "Media", "set.weather": "Weather", "set.agents": "Agents",
        "set.askPage": "Ask", "set.tools": "Tools", "set.focusPage": "Focus", "set.system": "System",
        "set.battery": "Battery", "set.radios": "Wi-Fi and Bluetooth",
        "set.answerHere": "Answer questions here", "set.notifyWaiting": "Notify: needs you",
        "set.notifyDone": "Notify: done", "set.sound": "Notification sound",
        "set.hooks": "Connections", "set.hooksHint": "Connecting adds hooks to the agent's settings file. A backup is kept.",
        "set.h24": "24-hour clock", "set.seconds": "Seconds", "set.fahrenheit": "Fahrenheit",
        "set.city": "City", "set.cityPlaceholder": "for the weather, e.g. Berlin",
        "set.cityNotFound": "not found", "set.offline": "offline, retrying",
        "set.lyrics": "Lyrics (lrclib.net)", "set.clipboard": "Clipboard history",
        "set.focusGuard": "Focus guard",
        "set.links": "Links on Home", "set.linkName": "Name", "set.linkUrl": "https://…",
        "set.sysIsland": "Summary in the island", "set.measure": "Measure",
        "set.about": "Perch %1",

        "accent.theme": "Theme", "accent.system": "System", "accent.custom": "Custom",
        "avatar.square": "Square", "avatar.round": "Round", "avatar.cat": "Cat", "avatar.blob": "Blob",
        "outfit.auto": "Automatic", "outfit.none": "None", "outfit.beanie": "Beanie", "outfit.cap": "Cap",
        "outfit.crown": "Crown", "outfit.party": "Party hat", "outfit.bow": "Bow", "outfit.headphones": "Headphones",
        "theme.glass": "Glass", "theme.pixel": "Pixel", "theme.minimal": "Minimal", "theme.terminal": "Terminal"
    })
}
