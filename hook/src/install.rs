//! Adds and removes the Perch hooks in the settings files of Claude Code and Codex.

use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use serde_json::{json, Map, Value};

use crate::ASK_TIMEOUT;

/// An agent whose hooks Perch can install.
pub struct Target {
    agent: &'static str,
    name: &'static str,
    file: &'static str,
    /// Hook events Perch listens to, and whether the event takes a tool matcher.
    events: &'static [(&'static str, bool)],
}

pub const CLAUDE: Target = Target {
    agent: "claude",
    name: "Claude Code",
    file: ".claude/settings.json",
    events: &[
        ("SessionStart", false),
        ("UserPromptSubmit", false),
        ("PreToolUse", true),
        ("PostToolUse", true),
        ("PostToolUseFailure", true),
        ("PermissionRequest", true),
        ("Notification", false),
        ("SubagentStart", false),
        ("SubagentStop", false),
        ("PreCompact", false),
        ("Stop", false),
        ("StopFailure", false),
        ("SessionEnd", false),
    ],
};

pub const CODEX: Target = Target {
    agent: "codex",
    name: "Codex",
    file: ".codex/hooks.json",
    events: &[
        ("SessionStart", false),
        ("UserPromptSubmit", false),
        ("PreToolUse", true),
        ("PostToolUse", true),
        ("PermissionRequest", true),
        ("Stop", false),
    ],
};

/// Command names that mark a hook as ours; the second one is the old name.
const MARKERS: [&str; 2] = ["perch-hook", "coucoum-hook"];

fn mentions_us(command: &str) -> bool {
    MARKERS.iter().any(|m| command.contains(m))
}

fn is_ours(group: &Value) -> bool {
    group["hooks"].as_array().is_some_and(|hooks| {
        hooks
            .iter()
            .any(|h| h["command"].as_str().is_some_and(mentions_us))
    })
}

/// Quotes a path for the shell, only if it needs it.
fn shell_quote(path: &str) -> String {
    let special = |c: char| c.is_whitespace() || "'\"$`\\".contains(c);
    if path.contains(special) {
        format!("'{}'", path.replace('\'', "'\\''"))
    } else {
        path.to_string()
    }
}

/// Edits the hooks in place. Returns whether anything changed.
fn apply(
    settings: &mut Value,
    target: &Target,
    exe: &str,
    uninstall: bool,
) -> Result<bool, String> {
    let before = settings.clone();
    let command = format!("{exe} --stdin {} auto", target.agent);
    let root = settings
        .as_object_mut()
        .ok_or("the settings file is not a JSON object")?;
    let hooks = root
        .entry("hooks")
        .or_insert_with(|| Value::Object(Map::new()))
        .as_object_mut()
        .ok_or("\"hooks\" is not an object")?;

    // Also clean up events that older versions listened to.
    let mut names: Vec<String> = hooks.keys().cloned().collect();
    for (event, _) in target.events {
        if !names.iter().any(|n| n == event) {
            names.push(event.to_string());
        }
    }
    for event in names {
        let wanted = target.events.iter().find(|(e, _)| *e == event);
        let list = match hooks.get_mut(&event) {
            None => hooks
                .entry(event.clone())
                .or_insert_with(|| Value::Array(Vec::new()))
                .as_array_mut(),
            Some(value) => value.as_array_mut(),
        };
        let Some(list) = list else {
            if wanted.is_none() {
                continue;
            }
            return Err(format!("\"{event}\" is not a list"));
        };
        let had = list.len();
        list.retain(|group| !is_ours(group));
        let removed = had != list.len();
        if let (Some((_, matcher)), false) = (wanted, uninstall) {
            let mut hook = json!({ "type": "command", "command": command });
            if event == "PermissionRequest" {
                // The hook gives up on its own a little earlier.
                hook["timeout"] = json!(ASK_TIMEOUT.as_secs() + 10);
            }
            let mut group = Map::new();
            if *matcher {
                group.insert("matcher".into(), json!("*"));
            }
            group.insert("hooks".into(), json!([hook]));
            list.push(Value::Object(group));
        }
        if list.is_empty() && (removed || wanted.is_some()) {
            hooks.shift_remove(&event);
        }
    }
    if hooks.is_empty() {
        root.shift_remove("hooks");
    }
    Ok(*settings != before)
}

/// Puts Perch in front of the status line so that it can read the account limits.
/// The user's own status line keeps working and is restored on removal.
fn apply_statusline(settings: &mut Value, exe: &str, uninstall: bool) {
    let Some(root) = settings.as_object_mut() else {
        return;
    };
    let current = root
        .get("statusLine")
        .and_then(|s| s["command"].as_str())
        .unwrap_or("")
        .to_string();
    let original = match mentions_us(&current) {
        true => current
            .split_once(" --then ")
            .map(|(_, rest)| shell_unquote(rest)),
        false => Some(current.clone()).filter(|c| !c.is_empty()),
    };
    if uninstall {
        if mentions_us(&current) {
            match original {
                Some(cmd) => root["statusLine"]["command"] = json!(cmd),
                None => {
                    root.shift_remove("statusLine");
                }
            }
        }
        return;
    }
    let command = match original {
        Some(cmd) => format!("{exe} statusline --then '{}'", cmd.replace('\'', "'\\''")),
        None => format!("{exe} statusline"),
    };
    let line = root
        .entry("statusLine")
        .or_insert_with(|| json!({ "type": "command" }));
    if let Some(line) = line.as_object_mut() {
        line.insert("command".into(), json!(command));
    }
}

/// Undoes the quoting of `apply_statusline`.
fn shell_unquote(text: &str) -> String {
    let text = text.trim();
    text.strip_prefix('\'')
        .and_then(|t| t.strip_suffix('\''))
        .unwrap_or(text)
        .replace("'\\''", "'")
}

/// Whether the hooks are in place, for the island.
pub fn status(target: &Target) -> bool {
    let Some(path) = default_path(target) else {
        return false;
    };
    std::fs::read_to_string(path)
        .ok()
        .and_then(|text| serde_json::from_str::<Value>(&text).ok())
        .is_some_and(|s| {
            target.events.iter().all(|(event, _)| {
                s["hooks"][event]
                    .as_array()
                    .is_some_and(|l| l.iter().any(is_ours))
            })
        })
}

fn default_path(target: &Target) -> Option<PathBuf> {
    std::env::var_os("HOME").map(|home| Path::new(&home).join(target.file))
}

/// Runs the installer and returns the exit code.
pub fn run(target: &Target, args: &[String], uninstall: bool) -> i32 {
    match try_run(target, args, uninstall) {
        Ok(()) => 0,
        Err((code, message)) => {
            eprintln!("perch-hook: {message}");
            code
        }
    }
}

fn try_run(target: &Target, args: &[String], uninstall: bool) -> Result<(), (i32, String)> {
    let mut dry_run = false;
    let mut statusline = false;
    let mut settings_path: Option<PathBuf> = None;
    let mut args = args.iter();
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--dry-run" => dry_run = true,
            "--statusline" if target.agent == "claude" => statusline = true,
            "--settings" => settings_path = args.next().map(PathBuf::from),
            other => return Err((2, format!("unknown option: {other}\n{}", crate::USAGE))),
        }
    }
    let fail = |message: String| (1, message);
    let path = settings_path
        .or_else(|| default_path(target))
        .ok_or_else(|| fail("could not find the home directory".into()))?;
    // Follow symbolic links, so that a linked settings file is not replaced.
    let path = std::fs::canonicalize(&path).unwrap_or(path);
    let exe = std::env::current_exe()
        .map_err(|e| fail(format!("could not determine the executable path: {e}")))?;
    if !uninstall && !dry_run && exe.components().any(|c| c.as_os_str() == "target") {
        return Err(fail(
            "run the installed perch-hook; a build directory is not a stable location".into(),
        ));
    }
    let exe = shell_quote(&exe.to_string_lossy());

    let original = std::fs::read_to_string(&path);
    let mut settings = match &original {
        Ok(text) if text.trim().is_empty() => Value::Object(Map::new()),
        Ok(text) => serde_json::from_str(text).map_err(|e| {
            fail(format!(
                "{} is not valid JSON ({e}); left untouched.",
                path.display()
            ))
        })?,
        Err(e) if e.kind() == ErrorKind::NotFound => Value::Object(Map::new()),
        Err(e) => return Err(fail(format!("could not read {}: {e}", path.display()))),
    };
    let before = settings.clone();

    apply(&mut settings, target, &exe, uninstall)
        .map_err(|e| fail(format!("{}: {e}; left untouched.", path.display())))?;
    if target.agent == "claude" && (statusline || uninstall) {
        apply_statusline(&mut settings, &exe, uninstall);
    }
    if settings == before {
        let what = if uninstall {
            "no Perch hooks found"
        } else {
            "already up to date"
        };
        println!("{}: {what}.", path.display());
        return Ok(());
    }

    let text = serde_json::to_string_pretty(&settings).expect("JSON values serialize") + "\n";
    if dry_run {
        println!("{text}");
        eprintln!("(--dry-run: nothing was written)");
        return Ok(());
    }

    if original.is_ok() {
        let secs = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |d| d.as_secs());
        let backup = path.with_extension(format!("json.perch-backup-{secs}"));
        std::fs::copy(&path, &backup)
            .map_err(|e| fail(format!("could not create a backup ({e}); left untouched.")))?;
        println!("backup: {}", backup.display());
    } else if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }

    // Write to a temporary file first so the settings are never left half-written.
    let tmp = path.with_extension("json.perch-tmp");
    let write = || -> std::io::Result<()> {
        std::fs::write(&tmp, &text)?;
        if let Ok(meta) = std::fs::metadata(&path) {
            std::fs::set_permissions(&tmp, meta.permissions())?;
        }
        std::fs::rename(&tmp, &path)
    };
    write().map_err(|e| fail(format!("could not write: {e}")))?;
    let what = if uninstall { "removed" } else { "installed" };
    println!("{}: {} hooks {what}.", path.display(), target.name);
    if !uninstall {
        println!("Restart running {} sessions to pick them up.", target.name);
        if target.agent == "codex" {
            println!("Codex asks you to trust new hooks: run /hooks in Codex once.");
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn install_is_idempotent_and_uninstall_restores() {
        let user = json!({
            "model": "x",
            "hooks": {
                "Stop": [{ "hooks": [{ "type": "command", "command": "say done" }] }],
                "Custom": []
            }
        });
        for target in [&CLAUDE, &CODEX] {
            let mut settings = user.clone();
            assert_eq!(
                apply(&mut settings, target, "/x/perch-hook", false),
                Ok(true)
            );
            assert_eq!(
                apply(&mut settings, target, "/x/perch-hook", false),
                Ok(false)
            );
            assert_eq!(settings["hooks"]["Stop"].as_array().unwrap().len(), 2);
            assert!(settings["hooks"]["PermissionRequest"][0]["hooks"][0]["timeout"].is_number());
            assert_eq!(
                apply(&mut settings, target, "/x/perch-hook", true),
                Ok(true)
            );
            assert_eq!(settings, user);
        }
    }

    #[test]
    fn old_hooks_are_replaced_everywhere() {
        let mut settings = json!({
            "hooks": {
                "Stop": [{ "hooks": [{ "command": "/x/coucoum-hook claude done" }] }],
                "TaskCreated": [{ "hooks": [{ "command": "/x/perch-hook old" }] }]
            }
        });
        apply(&mut settings, &CLAUDE, "perch-hook", false).unwrap();
        assert!(!settings.to_string().contains("coucoum"));
        assert!(settings["hooks"]["TaskCreated"].is_null());
    }

    #[test]
    fn unexpected_shapes_are_rejected() {
        let go = |v: Value| apply(&mut v.clone(), &CLAUDE, "c", false);
        assert!(go(json!([])).is_err());
        assert!(go(json!({ "hooks": 1 })).is_err());
        assert!(go(json!({ "hooks": { "Stop": {} } })).is_err());
        assert!(go(json!({ "hooks": { "SomethingElse": {} } })).is_ok());
    }

    #[test]
    fn status_line_is_wrapped_and_restored() {
        let own =
            json!({ "statusLine": { "type": "command", "command": "~/it's.sh", "padding": 0 } });
        for user in [own, json!({})] {
            let mut s = user.clone();
            apply_statusline(&mut s, "/x/perch-hook", false);
            let once = s.clone();
            apply_statusline(&mut s, "/x/perch-hook", false);
            assert_eq!(s, once);
            apply_statusline(&mut s, "/x/perch-hook", true);
            assert_eq!(s, user);
        }
    }

    #[test]
    fn paths_are_quoted_only_when_needed() {
        assert_eq!(shell_quote("/usr/bin/x"), "/usr/bin/x");
        assert_eq!(shell_quote("/a b/x"), "'/a b/x'");
        assert_eq!(shell_quote("/a'b"), "'/a'\\''b'");
    }
}
