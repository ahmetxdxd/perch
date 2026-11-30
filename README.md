# Perch

A dynamic island for KDE Plasma on Wayland that keeps you company while coding agents work.
It sits at the top of the screen, shows what your agents do, and opens when the cursor
rests on it.

## What it does

- **Agents** — Every Claude Code and Codex session with its state, history and last answer.
  Allow or deny permissions, answer questions and approve plans right in the island; the
  dialog in the terminal keeps working. Send instructions, jump to the terminal. Other
  command line agents work through `perch-hook wrap`.
- **Claude limits** — How much of the 5 hour and 7 day limits is used.
- **Ask** — Quick questions to your own `claude`, `codex`, `gemini`, `opencode` or `ollama`,
  with a screenshot for Claude if you like.
- **Home** — 21 widgets on a grid: drag, resize, add and remove them with the pencil.
- **Calendar** — Month and day view, reminders, the next event in the island. Reads Google,
  Nextcloud, iCloud and any other iCal address, `.ics` files and folders; your own events
  are added with a line like `Dentist 15:00-16:00`.
- **Media** — Controls for whatever plays, and lyrics: line by line in the closed island, in
  full on the page. Click a line to go there in the song.
- **Tools** — A tray for files (drag them in, drag them out), clipboard history, a note.
- **Focus** — A focus timer that speaks up when you drift off to a distraction.
- **System** — Processor, memory, disk, network, temperature.
- **Looks** — Nine themes, your own colours, fonts, corners, sizes, pictures, gradients, moving
  effects, colours from the album cover, eight characters, thirteen outfits. Save looks
  under a name, export everything as a file.

No accounts and no telemetry. Network requests are made only for the weather (if you set a
city, open-meteo.com), lyrics (if you turn them on, lrclib.net) and the calendar addresses
you add. Those addresses are secrets; the settings file is readable only by you, and an
export leaves them out. The clipboard history
stays in memory and skips what password managers mark as secret.

## Install

Needs KDE Plasma 6 on Wayland, Rust, CMake, a C++ compiler, Qt 6.7 or newer (with
Declarative and Shapes), LayerShellQt, KCalendarCore and, for the blur, KWindowSystem. On Arch:

```sh
sudo pacman -S --needed rust cmake ninja gcc qt6-base qt6-declarative qt6-wayland layer-shell-qt kcalendarcore kwindowsystem
```

Optional: `wl-clipboard` (clipboard history), `wireplumber` and `libpulse` (volume), `spectacle`
(screenshots), `tmux` (instructions to agents that run in it).

```sh
./install.sh
```

This builds everything, installs it in `~/.local` and starts it as a systemd user service.
Then open *Settings → Agents* in the island and press *Connect*. Running Claude Code
sessions have to be restarted once. `./install.sh --uninstall` removes everything again,
including the hooks.

## Use

Rest the cursor on the island to open it and on an icon to change the page; no clicks
needed. Tabs and the parts of the closed island can be dragged into another order.

| Command | |
| --- | --- |
| `perch toggle` | open or close the island |
| `perch open agents` | open a page |
| `perch ask why is the sky blue` | ask your assistant |
| `perch focus 25` | start a focus round |
| `perch settings` | open the settings window |
| `perch hide`, `perch quit` | hide or end it |

Bind these to keys in *System Settings → Keyboard → Shortcuts*.

| Hook | |
| --- | --- |
| `perch-hook install-claude --statusline` | connect Claude Code (a backup of its settings is kept) |
| `perch-hook install-codex` | connect Codex |
| `perch-hook wrap aider -- aider` | run any other agent and show it |
| `perch-hook status` | what is connected |

Set `PERCH_SKIP=1` to keep one session out of the island.

## Limits

- Cursor following, full screen hiding, the focus guard and jumping to a terminal use KWin
  scripts and are inactive on other compositors.
- Instructions are delivered immediately to agents that run in tmux, otherwise at the
  agent's next hook.

## Develop

```sh
cargo test && cargo clippy --all-targets -- -D warnings
cmake -S ui -B build -G Ninja && cmake --build build && ctest --test-dir build
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
