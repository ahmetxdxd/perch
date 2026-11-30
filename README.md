<div align="center">

<img src="packaging/perch.svg" width="72" alt="">

# Perch

**A dynamic island for KDE Plasma that keeps you company while coding agents work.**

<img src="docs/images/closed.png" alt="The closed island: a character, the time, the next event">

<img src="docs/images/home.png" width="620" alt="The open island with its home page">

</div>

Perch sits at the top of the screen, shows what your agents are doing, and opens when the
cursor rests on it. Everything in it can be rearranged, restyled or turned off.

## What it does

| | |
| --- | --- |
| **Agents** | Every Claude Code and Codex session with its state and last answer. Allow permissions, answer questions and approve plans in the island; the dialog in the terminal keeps working. |
| **Ask** | Quick questions to your own `claude`, `hermes`, `codex`, `gemini`, `agy`, `opencode` or `ollama`, with files or a screenshot. |
| **Actions** | Your own buttons and automations: prompts for agents, uploads, messages, web addresses, commands. |
| **Calendar** | Google Calendar in both directions, any iCal address, reminders, the next event in the island. |
| **Media** | Controls for whatever plays, and lyrics that follow the song. |
| **Tools** | A tray for files, clipboard history, a note. |
| **Focus, System** | A focus timer that notices distractions; processor, memory, disk, network, temperature. |
| **Home** | 22 widgets on a grid. Press the pencil to drag, resize, add and remove them. |

Nine themes, your own colours, fonts, shapes and pictures, moving effects, eight characters
with outfits. Save looks under a name, export everything as a file.

<div align="center">
<img src="docs/images/paper.png" width="270" alt="Paper theme"> <img src="docs/images/pixel.png" width="270" alt="Pixel theme"> <img src="docs/images/settings.png" width="240" alt="Settings">
</div>

## Install

Needs KDE Plasma 6 on Wayland, Rust, CMake, a C++ compiler, Qt 6.7 or newer (with
Declarative and Shapes), LayerShellQt, KCalendarCore and, for the blur, KWindowSystem. On Arch:

```sh
sudo pacman -S --needed rust cmake ninja gcc qt6-base qt6-declarative qt6-wayland layer-shell-qt kcalendarcore kwindowsystem
```

Optional: `wl-clipboard` (clipboard history), `wireplumber` and `libpulse` (volume), `spectacle`
(screenshots), `tmux` (instructions to agents that run in
it), `rclone` (uploads to Google Drive, Dropbox and other clouds).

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

### Actions

An action is something that happens *when* (by hand, with dropped files, with a copied text,
before an event, every day, when an agent is done or needs you) and *what*:

| What | |
| --- | --- |
| Ask an agent | Your own prompt, with names like `{files}`, `{text}`, `{title}` or `{today}` in it |
| Upload | Copies files to a cloud with rclone |
| Message | Sends text and files with Hermes, for example to Telegram |
| Web address | Posts JSON or text, for example to n8n, Home Assistant or ntfy |
| Command | Any shell command; files are `"$@"`, the rest is in `$PERCH_TEXT`, `$PERCH_TITLE`, ... |

Create them in *Settings → Actions*, or start from a ready-made one. Drag files onto the island
to choose between them. Agents can only read the files they get, unless you turn on *May act
without asking* for an action. Texts that others wrote, such as event titles, are marked as data in prompts.

### Google Calendar

*Settings → Calendar → Google account* reads and writes your calendars. It needs an OAuth
client of your own: in the [Google Cloud console](https://console.cloud.google.com/) enable the Calendar API, create a client of the type
*Desktop app*, download its JSON file and choose it in Perch. While the consent screen of that project
is in testing, Google ends the sign-in every seven days. To only read, the
secret iCal address of a calendar is enough.

### Command line

| Command | |
| --- | --- |
| `perch toggle` | open or close the island |
| `perch open agents` | open a page, or a part of one: `settings:calendar` |
| `perch ask why is the sky blue` | ask your assistant |
| `perch run "Upload to drive" FILE...` | start an action |
| `perch drop FILE...` | put files into the tray |
| `perch event Dentist 15:00-16:00` | add an event for today |
| `perch say TEXT` | show a text for a moment |
| `perch focus 25` | start a focus round |
| `perch settings` | open the settings window |
| `perch hide`, `perch quit` | hide or end it |

Bind these to keys in *System Settings → Keyboard → Shortcuts*, or let your agents use them.

| Hook | |
| --- | --- |
| `perch-hook install-claude --statusline` | connect Claude Code (a backup of its settings is kept) |
| `perch-hook install-codex` | connect Codex |
| `perch-hook wrap aider -- aider` | run any other agent and show it |
| `perch-hook status` | what is connected |

Set `PERCH_SKIP=1` to keep one session out of the island.

## Privacy

No accounts of ours and no telemetry. Perch contacts only what you set up: open-meteo.com for the
weather, lrclib.net for lyrics, your calendars, and the targets of your actions. Agents and
rclone use the network themselves. Calendar addresses, actions and the Google sign-in are stored in files only you
can read and are left out of exports. The clipboard history stays in memory and skips
what password managers mark as secret.

## Limits

- Cursor following, full screen hiding, the focus guard and jumping to a terminal use KWin
  scripts and are inactive on other compositors.
- Instructions are delivered immediately to agents that run in tmux, otherwise at the
  agent's next hook.

## Code

| Folder | |
| --- | --- |
| `ui/src` | the island's services (C++) |
| `ui/qml` | the interface (QML) |
| `daemon` | `perchd`, which keeps the state of all sessions (Rust) |
| `hook` | `perch-hook`, which the agents call (Rust) |
| `common` | shared by `daemon` and `hook` |
| `packaging` | desktop entry, icon, systemd units |

`cargo test` checks the Rust parts.
