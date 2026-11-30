# Architecture

```
Claude Code, Codex, ...  ──hooks──▶  perch-hook  ──┐
                                                   ├─ perch.sock ─▶  perchd  ◀─▶  perch (island)
any command  ──▶  perch-hook wrap  ────────────────┘
```

| Part | Language | Job |
| --- | --- | --- |
| `common/` | Rust | paths, `/proc` helpers |
| `daemon/` | Rust | `perchd`: the state of all sessions, open questions, instructions |
| `hook/` | Rust | `perch-hook`: called by the agents; installs and removes hooks |
| `ui/src/app.h` | C++ | `App`: owns the services and the window and connects them |
| `ui/src/agents/` | C++ | sessions, questions to agents (`agentcmd.h` starts them), actions |
| `ui/src/desktop/` | C++ | KWin, volume, radios, clipboard, tray, notifications, D-Bus |
| `ui/src/media/`, `ui/src/time/` | C++ | players, lyrics, covers; calendar, Google, weather, focus, note |
| `ui/qml/` | QML | `Main.qml` is the window; `island/`, `pages/`, `settings/`, `controls/` |

## Protocol

`$XDG_RUNTIME_DIR/perch.sock`, one JSON object per line.

- From hooks: `event`, `end`, `subagent`, `usage`, `take` (fetch waiting instructions) and
  `ask`, which stays connected until it is answered or gives up.
- From the island: `subscribe`, then `instruct`, `key`, `answer`, `dismiss`. The daemon accepts
  these only from the `perch` program next to it (checked through the peer's
  `/proc/<pid>/exe`), so that no other program can approve permissions.
- To the island: `snapshot` with all sessions, after every change.

The exact fields are in `daemon/src/proto.rs`. State survives a restart of the daemon in
`perch-state.json` in the runtime directory.

## Questions

Claude Code's `PermissionRequest` hook runs while its dialog is on the screen. `perch-hook`
forwards the question; whichever answers first wins. Without an island, after five minutes,
or with *In terminal*, the hook returns nothing and the dialog remains.

## Actions

`actions.h` keeps them in `~/.config/perch/actions.json` and runs up to three at once. Values reach
shell commands only as arguments and variables, never as part of the command. In prompts,
`fill` wraps what others wrote into `<data>`. `rclone` runs with `--suffix`, so nothing is overwritten.

## Interface

Services are C++ objects, one per header, known to QML by the names given in `app.h`. Settings are listed
in `settings.h`; QML reads and writes them as `settings.<name>`. All texts are in
`Strings.qml`. The singleton `Theme` turns a theme and the user's choices into the colours everything uses.

`SettingsPage.qml` is shown both in the island and in `SettingsWindow.qml`. A widget for Home
needs an entry in `sizesOf` and `useful` (`HomePage.qml`), a component in `HomeWidget.qml` and
its name in `Strings.qml`.

A section of the settings is one file, named in `SettingsPage.qml`.

The window is a layer surface of fixed size. `WindowHelper::setShape` limits its input to the
island, so clicks beside it reach the windows below. Hover handlers belong on the island's
parent: a button with hover takes the hover away from its siblings.

`perch --grab DIR` saves a picture of every page. With `QT_QPA_PLATFORM=offscreen` and a private
D-Bus session this needs no screen, but draws icons through the software renderer, which
leaves traces; nested `kwin_wayland --virtual` shows the real thing.
