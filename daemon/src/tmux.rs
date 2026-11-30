//! Types text and keys into the tmux pane an agent runs in.

use std::time::Duration;

use tokio::process::Command;

const MAX_PARENT_HOPS: usize = 32;
/// Lets the terminal application take in the pasted text before Enter.
const ENTER_DELAY: Duration = Duration::from_millis(150);

pub enum Payload {
    Text(String),
    Key(&'static str),
}

/// Parses the `#{pane_id} #{pane_pid}` lines of `tmux list-panes`.
fn parse_panes(out: &str) -> Vec<(String, u32)> {
    out.lines()
        .filter_map(|line| {
            let (id, pid) = line.split_once(' ')?;
            Some((id.to_string(), pid.trim().parse().ok()?))
        })
        .collect()
}

/// Finds the tmux pane a process runs in by walking up its ancestors.
fn pane_for(mut pid: u32, panes: &[(String, u32)]) -> Option<String> {
    for _ in 0..MAX_PARENT_HOPS {
        if let Some((id, _)) = panes.iter().find(|(_, p)| *p == pid) {
            return Some(id.clone());
        }
        let (_, ppid) = perch_common::process(pid)?;
        if ppid <= 1 {
            return None;
        }
        pid = ppid;
    }
    None
}

async fn run(args: &[&str]) -> Result<(), String> {
    match Command::new("tmux").args(args).status().await {
        Ok(status) if status.success() => Ok(()),
        _ => Err("tmux send-keys failed".to_string()),
    }
}

pub async fn deliver(pid: Option<u32>, payload: &Payload) -> Result<(), String> {
    let pid = pid.ok_or_else(|| "no pid".to_string())?;
    let out = Command::new("tmux")
        .args(["list-panes", "-a", "-F", "#{pane_id} #{pane_pid}"])
        .output()
        .await
        .map_err(|e| format!("could not run tmux: {e}"))?;
    if !out.status.success() {
        return Err("no tmux server".to_string());
    }
    let panes = parse_panes(&String::from_utf8_lossy(&out.stdout));
    let pane = pane_for(pid, &panes).ok_or("agent is not inside a tmux pane")?;
    match payload {
        Payload::Text(text) => {
            let line = text.replace('\n', " ");
            run(&["send-keys", "-t", &pane, "-l", "--", &line]).await?;
            tokio::time::sleep(ENTER_DELAY).await;
            run(&["send-keys", "-t", &pane, "Enter"]).await
        }
        Payload::Key(key) => run(&["send-keys", "-t", &pane, key]).await,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn panes_are_parsed_and_matched_by_ancestor() {
        let parent = std::os::unix::process::parent_id();
        let panes = parse_panes(&format!("%1 1\nbroken\n%7 {parent}\n"));
        assert_eq!(panes.len(), 2);
        assert_eq!(pane_for(std::process::id(), &panes).as_deref(), Some("%7"));
        assert_eq!(pane_for(std::process::id(), &[]), None);
    }
}
