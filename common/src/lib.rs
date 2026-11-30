//! Pieces shared by `perchd` and `perch-hook`.

use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

pub const VERSION: &str = env!("CARGO_PKG_VERSION");

/// A file in the user's runtime directory, with a per-user fallback in `/tmp`.
pub fn runtime_file(name: &str) -> PathBuf {
    match std::env::var_os("XDG_RUNTIME_DIR") {
        Some(dir) if !dir.is_empty() => Path::new(&dir).join(format!("perch{name}")),
        _ => {
            let uid = std::fs::metadata("/proc/self").map_or(0, |m| m.uid());
            PathBuf::from(format!("/tmp/perch-{uid}{name}"))
        }
    }
}

pub fn socket_path() -> PathBuf {
    runtime_file(".sock")
}

/// Splits `/proc/<pid>/stat` into the command name and the parent pid.
pub fn parse_stat(stat: &str) -> Option<(String, u32)> {
    // The command name may itself contain parentheses.
    let open = stat.find('(')?;
    let close = stat.rfind(')')?;
    let name = stat.get(open + 1..close)?.to_string();
    let ppid = stat[close + 1..].split_whitespace().nth(1)?.parse().ok()?;
    Some((name, ppid))
}

/// Command name and parent of a running process.
pub fn process(pid: u32) -> Option<(String, u32)> {
    parse_stat(&std::fs::read_to_string(format!("/proc/{pid}/stat")).ok()?)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stat_with_odd_command_names() {
        assert_eq!(
            parse_stat("12 (tmux: (x) y) S 7 12 12 0"),
            Some(("tmux: (x) y".into(), 7))
        );
        assert_eq!(parse_stat("garbage"), None);
        assert_eq!(parse_stat(")("), None);
    }

    #[test]
    fn own_process_is_found() {
        let (_, ppid) = process(std::process::id()).unwrap();
        assert_eq!(ppid, std::os::unix::process::parent_id());
    }
}
