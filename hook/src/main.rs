//! perch-hook: called by the hooks of AI agents; forwards their state to perchd.
//!
//! It must never get in the agent's way: if the daemon is not running it exits
//! quietly, and stdin is only touched when `--stdin` is given.

mod claude;
mod install;

use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::{Command, ExitCode, Stdio};
use std::time::Duration;

use serde_json::{json, Value};

pub const USAGE: &str = "\
usage: perch-hook [--stdin] [--pid N] <agent> <idle|thinking|tool|waiting|error|done|end|auto> [detail]
       perch-hook wrap <agent> -- <command...>  run a command and report it as an agent
       perch-hook statusline [--then COMMAND]   Claude Code status line that also reports limits
       perch-hook install-claude [--statusline] [--dry-run] [--settings FILE]
       perch-hook install-codex [--dry-run] [--settings FILE]
       perch-hook uninstall-claude | uninstall-codex
       perch-hook status                        which agents are connected
       perch-hook --version";

/// Processes between the hook and the agent that are not the agent itself.
const WRAPPERS: [&str; 11] = [
    "sh",
    "bash",
    "zsh",
    "dash",
    "ash",
    "fish",
    "env",
    "nice",
    "nohup",
    "timeout",
    "perch-hook",
];
const MAX_PARENT_HOPS: usize = 8;
const REPLY_CHARS: usize = 4000;

const WRITE_TIMEOUT: Duration = Duration::from_millis(200);
const READ_TIMEOUT: Duration = Duration::from_millis(400);
/// How long the island may answer; the terminal dialog stays usable meanwhile.
pub const ASK_TIMEOUT: Duration = Duration::from_secs(300);

/// Finds the agent: the nearest ancestor that is not a shell or a wrapper.
fn agent_pid() -> Option<u32> {
    let mut pid = std::os::unix::process::parent_id();
    for _ in 0..MAX_PARENT_HOPS {
        if pid <= 1 {
            return None;
        }
        let (name, ppid) = perch_common::process(pid)?;
        if !WRAPPERS.contains(&name.as_str()) {
            return Some(pid);
        }
        pid = ppid;
    }
    None
}

fn connect() -> Option<UnixStream> {
    let stream = UnixStream::connect(perch_common::socket_path()).ok()?;
    let _ = stream.set_write_timeout(Some(WRITE_TIMEOUT));
    Some(stream)
}

/// Sends one message and, with a timeout, waits for a one-line answer.
fn send(stream: &mut UnixStream, msg: &Value, wait: Option<Duration>) -> Option<Value> {
    stream.write_all(format!("{msg}\n").as_bytes()).ok()?;
    stream.set_read_timeout(Some(wait?)).ok()?;
    let mut line = String::new();
    BufReader::new(stream).read_line(&mut line).ok()?;
    serde_json::from_str(&line).ok()
}

fn read_stdin() -> Value {
    let mut text = String::new();
    let _ = std::io::stdin().read_to_string(&mut text);
    serde_json::from_str(&text).unwrap_or(Value::Null)
}

fn statusline(args: &[String]) -> ExitCode {
    let mut text = String::new();
    let _ = std::io::stdin().read_to_string(&mut text);
    let payload: Value = serde_json::from_str(&text).unwrap_or(Value::Null);
    if let Some(usage) = claude::usage(&payload) {
        if let Some(mut stream) = connect() {
            let msg = json!({ "type": "usage", "agent": "claude", "usage": usage });
            send(&mut stream, &msg, None);
        }
    }
    if let [flag, command] = args {
        if flag == "--then" {
            let child = Command::new("sh")
                .args(["-c", command])
                .stdin(Stdio::piped())
                .spawn();
            if let Ok(mut child) = child {
                if let Some(mut stdin) = child.stdin.take() {
                    let _ = stdin.write_all(text.as_bytes());
                }
                let _ = child.wait();
            }
            return ExitCode::SUCCESS;
        }
    }
    println!("{}", claude::status_text(&payload));
    ExitCode::SUCCESS
}

/// Runs a command that has no hooks of its own and reports its start and end.
fn wrap(args: &[String]) -> ExitCode {
    let (agent, command) = match args {
        [agent, dashes, command @ ..] if dashes == "--" && !command.is_empty() => (agent, command),
        _ => {
            eprintln!("{USAGE}");
            return ExitCode::from(2);
        }
    };
    let mut child = match Command::new(&command[0]).args(&command[1..]).spawn() {
        Ok(child) => child,
        Err(e) => {
            eprintln!("perch-hook: {}: {e}", command[0]);
            return ExitCode::from(127);
        }
    };
    let id = child.id();
    let project = project_of(&Value::Null);
    let detail = claude::one_line(&command.join(" "), claude::SUMMARY_CHARS);
    let report = |msg: Value| {
        if let Some(mut stream) = connect() {
            send(&mut stream, &msg, None);
        }
    };
    let running = format!("run-{id}");
    report(json!({
        "type": "event", "agent": agent, "session": running, "state": "thinking",
        "detail": detail, "pid": id, "project": project, "prompt": detail,
    }));
    let code = child.wait().ok().and_then(|s| s.code()).unwrap_or(1);
    // Without a pid the result outlives the process.
    report(json!({ "type": "end", "agent": agent, "session": running }));
    report(json!({
        "type": "event", "agent": agent, "session": format!("ran-{id}"),
        "state": if code == 0 { "done" } else { "error" },
        "detail": detail, "project": project, "prompt": detail,
    }));
    ExitCode::from(code.clamp(0, 255) as u8)
}

fn project_of(payload: &Value) -> String {
    let cwd = match payload["cwd"].as_str() {
        Some(dir) => PathBuf::from(dir),
        None => std::env::current_dir().unwrap_or_default(),
    };
    cwd.file_name()
        .map_or_else(String::new, |n| n.to_string_lossy().into_owned())
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let rest = args.get(1..).unwrap_or_default();
    let code = |c: i32| ExitCode::from(c as u8);
    match args.first().map(String::as_str) {
        Some("install-claude") => return code(install::run(&install::CLAUDE, rest, false)),
        Some("uninstall-claude") => return code(install::run(&install::CLAUDE, rest, true)),
        Some("install-codex") => return code(install::run(&install::CODEX, rest, false)),
        Some("uninstall-codex") => return code(install::run(&install::CODEX, rest, true)),
        Some("statusline") => return statusline(rest),
        Some("wrap") => return wrap(rest),
        Some("status") => {
            let status = json!({
                "claude": install::status(&install::CLAUDE),
                "codex": install::status(&install::CODEX),
            });
            println!("{status}");
            return ExitCode::SUCCESS;
        }
        Some("--version") => {
            println!("perch-hook {}", perch_common::VERSION);
            return ExitCode::SUCCESS;
        }
        Some("-h" | "--help") => {
            println!("{USAGE}");
            return ExitCode::SUCCESS;
        }
        _ => {}
    }
    report(args)
}

/// Reports one state or hook event.
fn report(args: Vec<String>) -> ExitCode {
    let mut use_stdin = false;
    let mut pid: Option<u32> = std::env::var("PERCH_PID").ok().and_then(|p| p.parse().ok());
    let mut rest: Vec<String> = Vec::new();
    let mut args = args.into_iter();
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--stdin" => use_stdin = true,
            "--pid" => pid = args.next().and_then(|p| p.parse().ok()),
            _ => rest.push(arg),
        }
    }
    let known = |s: &str| {
        matches!(
            s,
            "idle" | "thinking" | "tool" | "waiting" | "error" | "done" | "end" | "auto"
        )
    };
    if rest.len() < 2 || !known(&rest[1]) {
        eprintln!("{USAGE}");
        return ExitCode::from(2);
    }
    let agent = &rest[0];
    let auto = rest[1] == "auto";
    // Set by the island for agents it runs itself.
    if std::env::var_os("PERCH_SKIP").is_some() {
        return ExitCode::SUCCESS;
    }
    let payload = if use_stdin { read_stdin() } else { Value::Null };
    let event = payload["hook_event_name"].as_str().unwrap_or("");

    let pid = pid.or_else(agent_pid);
    let session = payload["session_id"]
        .as_str()
        .map(str::to_string)
        .or_else(|| {
            std::env::var("PERCH_SESSION")
                .ok()
                .filter(|s| !s.is_empty())
        })
        .or_else(|| pid.map(|p| p.to_string()))
        .unwrap_or_else(|| "default".to_string());
    let project = project_of(&payload);

    let Some(mut stream) = connect() else {
        return ExitCode::SUCCESS;
    };

    if auto && matches!(event, "SubagentStart" | "SubagentStop") {
        let delta = if event == "SubagentStart" { 1 } else { -1 };
        let msg = json!({ "type": "subagent", "agent": agent, "session": session, "delta": delta });
        send(&mut stream, &msg, None);
        return ExitCode::SUCCESS;
    }
    if auto && event == "PermissionRequest" {
        let msg = json!({
            "type": "ask", "agent": agent, "session": session, "pid": pid, "project": project,
            "ask": claude::ask(&payload),
        });
        let reply = send(&mut stream, &msg, Some(ASK_TIMEOUT)).unwrap_or(Value::Null);
        if let Some(out) = claude::decision_output(agent, &payload, &reply["decision"]) {
            println!("{out}");
            return ExitCode::SUCCESS;
        }
        // Not answered here: the user is needed in the terminal.
        match connect() {
            Some(fresh) => stream = fresh,
            None => return ExitCode::SUCCESS,
        }
    }

    let (state, auto_detail) = if auto {
        match claude::auto_state(&payload) {
            Some((state, detail)) => (state.to_string(), detail),
            None => return ExitCode::SUCCESS,
        }
    } else {
        (rest[1].clone(), String::new())
    };
    let mut detail = rest.get(2).cloned().unwrap_or(auto_detail);
    if rest.len() < 3 && detail.is_empty() && !auto {
        detail = payload["tool_name"].as_str().unwrap_or("").to_string();
    }

    let msg = if state == "end" {
        json!({ "type": "end", "agent": agent, "session": session })
    } else {
        let text = |on: &str, field: &str| match event == on {
            true => claude::clip(payload[field].as_str().unwrap_or(""), REPLY_CHARS),
            false => String::new(),
        };
        let finished = matches!(event, "PostToolUse" | "PostToolUseFailure");
        json!({
            "type": "event",
            "agent": agent,
            "session": session,
            "state": state,
            "detail": detail,
            "pid": pid,
            "project": project,
            "prompt": text("UserPromptSubmit", "prompt"),
            "reply": text("Stop", "last_assistant_message"),
            "sig": if finished { claude::signature(&payload) } else { String::new() },
        })
    };
    send(&mut stream, &msg, None);

    // These events let the agent receive text from its hook.
    if auto && matches!(event, "PostToolUse" | "UserPromptSubmit" | "Stop") {
        let take = json!({ "type": "take", "agent": agent, "session": session });
        let reply = send(&mut stream, &take, Some(READ_TIMEOUT)).unwrap_or(Value::Null);
        if let Some(out) = claude::delivery_output(event, &reply) {
            println!("{out}");
        }
    }
    ExitCode::SUCCESS
}
