//! perchd: collects agent events from a Unix socket and publishes snapshots of
//! all live sessions to its subscribers (the Perch island).

mod hub;
mod proto;
mod tmux;

use std::os::unix::fs::PermissionsExt;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::Duration;

use serde_json::{json, Value};
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};
use tokio::signal::unix::{signal, SignalKind};

use hub::{Hub, Key};
use proto::{Delivery, Incoming};
use tmux::Payload;

const SWEEP_INTERVAL: Duration = Duration::from_secs(5);
/// Longest accepted line; plans and diffs are well below this.
const MAX_LINE: u64 = 1024 * 1024;

type Shared = Arc<Mutex<Hub>>;

fn lock(hub: &Shared) -> MutexGuard<'_, Hub> {
    hub.lock().unwrap_or_else(|e| e.into_inner())
}

/// The only program that may speak for the user: the `perch` next to this binary.
/// Otherwise an agent could approve its own permission requests.
fn island_exe() -> Option<PathBuf> {
    if let Some(path) = std::env::var_os("PERCH_UI_EXE") {
        return std::fs::canonicalize(path).ok();
    }
    let dir = std::env::current_exe().ok()?.parent()?.to_path_buf();
    std::fs::canonicalize(dir.join("perch")).ok()
}

fn trusted(stream: &UnixStream) -> bool {
    let pid = stream.peer_cred().ok().and_then(|c| c.pid());
    let Some(exe) = pid.and_then(|p| std::fs::read_link(format!("/proc/{p}/exe")).ok()) else {
        return false;
    };
    // After an update the running island shows up as "perch (deleted)".
    let exe = exe.to_string_lossy();
    let exe = exe.strip_suffix(" (deleted)").unwrap_or(&exe);
    island_exe().is_some_and(|island| island.to_string_lossy() == exe)
}

/// Types the payload into the agent's tmux pane in the background. With
/// `keep_queued` a failure leaves the instruction queued for the agent's hook.
fn spawn_delivery(
    hub: Shared,
    key: Key,
    pid: Option<u32>,
    id: u64,
    payload: Payload,
    keep_queued: bool,
) {
    tokio::spawn(async move {
        let result = tmux::deliver(pid, &payload).await;
        let mut hub = lock(&hub);
        match result {
            Ok(()) => hub.set_delivery(&key, id, Delivery::Delivered, "tmux"),
            Err(_) if keep_queued => {}
            Err(_) => hub.set_delivery(&key, id, Delivery::Failed, ""),
        }
    });
}

/// Counts a subscriber that can answer, for as long as it is connected.
struct Answerer(Shared);

impl Answerer {
    fn new(hub: &Shared) -> Self {
        lock(hub).answerers += 1;
        Answerer(hub.clone())
    }
}

impl Drop for Answerer {
    fn drop(&mut self) {
        lock(&self.0).answerers -= 1;
    }
}

async fn handle(stream: UnixStream, hub: Shared) {
    let trusted = trusted(&stream);
    let (rd, wr) = stream.into_split();
    let mut wr = Some(wr);
    let mut writer: Option<tokio::task::JoinHandle<()>> = None;
    let mut answerer: Option<Answerer> = None;
    let mut reader = BufReader::new(rd);
    let mut line = String::new();

    loop {
        line.clear();
        match (&mut reader).take(MAX_LINE).read_line(&mut line).await {
            Ok(0) | Err(_) => break,
            Ok(_) if !line.ends_with('\n') && line.len() as u64 >= MAX_LINE => break,
            Ok(_) => {}
        }
        let msg = match serde_json::from_str::<Incoming>(line.trim_end()) {
            Ok(msg) => msg,
            Err(e) => {
                eprintln!("perchd: ignored invalid message: {e}");
                continue;
            }
        };
        match msg {
            Incoming::Event(e) => lock(&hub).upsert(e.session, &e.sig),
            Incoming::End { agent, session } => lock(&hub).remove(&(agent, session)),
            Incoming::Subagent {
                agent,
                session,
                delta,
            } => lock(&hub).subagent(&(agent, session), delta.signum()),
            Incoming::Usage { agent, usage } => lock(&hub).set_usage(agent, usage),
            Incoming::Ask {
                agent,
                session,
                pid,
                project,
                ask,
            } => {
                let key = (agent, session);
                let asked = lock(&hub).ask(&key, pid, project, ask);
                let mut decision = Value::Null;
                if let Some((id, rx)) = asked {
                    let mut rest = [0u8; 1];
                    tokio::select! {
                        answer = rx => decision = answer.unwrap_or(Value::Null),
                        // The asking hook is gone: answered in the terminal or timed out.
                        _ = reader.read(&mut rest) => {}
                    }
                    lock(&hub).close_ask(&key, id);
                }
                if let Some(wr) = wr.as_mut() {
                    let reply = json!({ "type": "decision", "decision": decision });
                    let _ = wr.write_all(format!("{reply}\n").as_bytes()).await;
                }
                break;
            }
            Incoming::Subscribe { answers } => {
                // Only subscribers are written to; hooks send one line and leave.
                if let Some(mut wr) = wr.take() {
                    let mut rx = lock(&hub).subscribe();
                    writer = Some(tokio::spawn(async move {
                        loop {
                            let snapshot = format!("{}\n", rx.borrow_and_update().as_str());
                            if wr.write_all(snapshot.as_bytes()).await.is_err() {
                                break;
                            }
                            if rx.changed().await.is_err() {
                                break;
                            }
                        }
                    }));
                }
                answerer = (answers && trusted).then(|| Answerer::new(&hub));
            }
            Incoming::Take { agent, session } => {
                let items = lock(&hub).take(&(agent, session));
                if let Some(wr) = wr.as_mut() {
                    let reply = json!({ "type": "instructions", "items": items });
                    let _ = wr.write_all(format!("{reply}\n").as_bytes()).await;
                }
            }
            Incoming::Instruct { .. }
            | Incoming::Key { .. }
            | Incoming::Answer { .. }
            | Incoming::Dismiss { .. }
                if !trusted =>
            {
                eprintln!("perchd: refused a command that did not come from the island");
            }
            Incoming::Instruct {
                agent,
                session,
                text,
            } => {
                let key = (agent, session);
                let added = lock(&hub).add_instruction(&key, &text);
                if let Some((pid, id, text)) = added {
                    // These agents' hooks can pick the instruction up later.
                    let keep = matches!(key.0.as_str(), "claude" | "codex");
                    spawn_delivery(hub.clone(), key, pid, id, Payload::Text(text), keep);
                }
            }
            Incoming::Key {
                agent,
                session,
                key: name,
            } => {
                let (tmux_key, label) = match name.as_str() {
                    "enter" => ("Enter", "✓ allow"),
                    "escape" => ("Escape", "✗ deny"),
                    _ => continue,
                };
                let key = (agent, session);
                let added = lock(&hub).add_instruction(&key, label);
                if let Some((pid, id, _)) = added {
                    spawn_delivery(hub.clone(), key, pid, id, Payload::Key(tmux_key), false);
                }
            }
            Incoming::Answer {
                agent,
                session,
                id,
                decision,
            } => lock(&hub).answer(&(agent, session), id, decision),
            Incoming::Dismiss { agent, session } => lock(&hub).remove(&(agent, session)),
        }
    }
    drop(answerer);
    if let Some(writer) = writer {
        writer.abort();
    }
}

#[tokio::main(flavor = "current_thread")]
async fn main() -> std::io::Result<()> {
    if std::env::args().any(|a| a == "--version") {
        println!("perchd {}", perch_common::VERSION);
        return Ok(());
    }
    let path = perch_common::socket_path();
    if UnixStream::connect(&path).await.is_ok() {
        eprintln!("perchd is already running: {}", path.display());
        return Ok(());
    }
    let _ = std::fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600))?;
    eprintln!("perchd listening on {}", path.display());

    let state_path = perch_common::runtime_file("-state.json");
    let hub: Shared = Arc::new(Mutex::new(Hub::new()));
    if let Ok(text) = std::fs::read_to_string(&state_path) {
        lock(&hub).restore(&text);
    }

    let mut saved = String::new();
    let mut save = |hub: &Shared| {
        let text = lock(hub).snapshot();
        if text != saved && write_private(&state_path, &text).is_ok() {
            saved = text;
        }
    };
    let mut tick = tokio::time::interval(SWEEP_INTERVAL);
    let mut term = signal(SignalKind::terminate())?;
    let mut int = signal(SignalKind::interrupt())?;
    loop {
        tokio::select! {
            accepted = listener.accept() => match accepted {
                Ok((stream, _)) => {
                    tokio::spawn(handle(stream, hub.clone()));
                }
                Err(e) => eprintln!("perchd: accept failed: {e}"),
            },
            _ = tick.tick() => {
                lock(&hub).sweep();
                save(&hub);
            }
            _ = term.recv() => break,
            _ = int.recv() => break,
        }
    }
    save(&hub);
    let _ = std::fs::remove_file(&path);
    Ok(())
}

/// Replaces the file atomically; prompts and answers are nobody else's business.
fn write_private(path: &std::path::Path, text: &str) -> std::io::Result<()> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    let tmp = path.with_extension("tmp");
    let mut file = std::fs::OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(0o600)
        .open(&tmp)?;
    file.write_all(text.as_bytes())?;
    std::fs::rename(&tmp, path)
}
