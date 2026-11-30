//! Translates between agent hook payloads (Claude Code, Codex) and the daemon.

use serde_json::{json, Map, Value};

pub const SUMMARY_CHARS: usize = 60;
pub const MESSAGE_CHARS: usize = 90;
const BODY_CHARS: usize = 4000;

/// Collapses whitespace and shortens the text to `max` characters.
pub fn one_line(text: &str, max: usize) -> String {
    let line = text.split_whitespace().collect::<Vec<_>>().join(" ");
    if line.chars().count() > max {
        let cut: String = line.chars().take(max - 1).collect();
        format!("{cut}…")
    } else {
        line
    }
}

/// Shortens a multi-line text.
pub fn clip(text: &str, max: usize) -> String {
    let text = text.trim();
    if text.chars().count() > max {
        let cut: String = text.chars().take(max).collect();
        format!("{cut}\n…")
    } else {
        text.to_string()
    }
}

/// Describes a tool call, for example `Bash · cargo build`.
pub fn tool_summary(payload: &Value) -> String {
    let tool = payload["tool_name"].as_str().unwrap_or("");
    let input = &payload["tool_input"];
    let field = |name: &str| input[name].as_str().filter(|s| !s.is_empty());

    let detail = if let Some(path) = field("file_path").or_else(|| field("notebook_path")) {
        Some(path.rsplit('/').next().unwrap_or(path).to_string())
    } else if let Some(text) = field("command")
        .or_else(|| field("pattern"))
        .or_else(|| field("query"))
        .or_else(|| field("prompt"))
    {
        Some(one_line(text, SUMMARY_CHARS))
    } else if let Some(url) = field("url") {
        let host = url
            .trim_start_matches("https://")
            .trim_start_matches("http://");
        Some(host.split('/').next().unwrap_or(url).to_string())
    } else {
        field("description")
            .or_else(|| field("path"))
            .map(|text| one_line(text, SUMMARY_CHARS))
    };

    match detail {
        Some(detail) if !tool.is_empty() => format!("{tool} · {detail}"),
        Some(detail) => detail,
        None => tool.to_string(),
    }
}

/// Maps a hook event to a state and its detail text.
pub fn auto_state(payload: &Value) -> Option<(&'static str, String)> {
    let text = |name: &str| payload[name].as_str().unwrap_or("");
    Some(match payload["hook_event_name"].as_str()? {
        "SessionStart" => ("idle", String::new()),
        "UserPromptSubmit" => ("thinking", one_line(text("prompt"), MESSAGE_CHARS)),
        "PreToolUse" => ("tool", tool_summary(payload)),
        "PostToolUse" | "PostToolUseFailure" => ("thinking", String::new()),
        "PermissionRequest" => ("waiting", tool_summary(payload)),
        "PreCompact" => ("tool", "Compact".to_string()),
        "Notification" => match text("notification_type") {
            "idle_prompt" => ("idle", String::new()),
            ""
            | "permission_prompt"
            | "elicitation_dialog"
            | "elicitation_url_dialog"
            | "agent_needs_input" => ("waiting", one_line(text("message"), MESSAGE_CHARS)),
            _ => return None,
        },
        "Stop" => ("done", String::new()),
        "StopFailure" => ("error", one_line(text("error"), MESSAGE_CHARS)),
        "SessionEnd" => ("end", String::new()),
        _ => return None,
    })
}

/// Identifies a tool call across the events it causes.
pub fn signature(payload: &Value) -> String {
    format!("{}{}", payload["tool_name"], payload["tool_input"])
}

fn pretty_input(payload: &Value) -> String {
    let input = &payload["tool_input"];
    let field = |name: &str| input[name].as_str();
    let mark = |sign: &str, text: &str| {
        text.lines()
            .map(|l| format!("{sign} {l}"))
            .collect::<Vec<_>>()
            .join("\n")
    };
    if let Some(command) = field("command") {
        return match field("description") {
            Some(d) if !d.is_empty() => format!("{command}\n\n# {d}"),
            _ => command.to_string(),
        };
    }
    if let (Some(path), Some(old), Some(new)) =
        (field("file_path"), field("old_string"), field("new_string"))
    {
        return format!("{path}\n{}\n{}", mark("-", old), mark("+", new));
    }
    if let (Some(path), Some(content)) = (field("file_path"), field("content")) {
        return format!("{path}\n{}", mark("+", content));
    }
    if let Some(url) = field("url") {
        return url.to_string();
    }
    match input.as_object() {
        Some(map) if map.is_empty() => String::new(),
        Some(_) => serde_json::to_string_pretty(input).unwrap_or_default(),
        None => String::new(),
    }
}

/// Turns a `PermissionRequest` into a question for the island.
pub fn ask(payload: &Value) -> Value {
    let input = &payload["tool_input"];
    let (kind, title, body) = match payload["tool_name"].as_str().unwrap_or("") {
        "AskUserQuestion" if input["questions"].is_array() => {
            let first = input["questions"][0]["question"].as_str().unwrap_or("");
            ("question", one_line(first, MESSAGE_CHARS), String::new())
        }
        "ExitPlanMode" => (
            "plan",
            "Plan".to_string(),
            clip(input["plan"].as_str().unwrap_or(""), BODY_CHARS * 2),
        ),
        _ => (
            "permission",
            tool_summary(payload),
            clip(&pretty_input(payload), BODY_CHARS),
        ),
    };
    let questions = if kind == "question" {
        input["questions"].clone()
    } else {
        Value::Null
    };
    let can_remember = kind == "permission"
        && payload["permission_suggestions"]
            .as_array()
            .is_some_and(|s| !s.is_empty());
    json!({
        "kind": kind,
        "title": title,
        "body": body,
        "questions": questions,
        "can_remember": can_remember,
        "sig": signature(payload),
    })
}

/// Turns the user's decision into the hook output. `None` leaves the question to
/// the terminal.
pub fn decision_output(agent: &str, payload: &Value, decision: &Value) -> Option<String> {
    let mut out = Map::new();
    match decision["behavior"].as_str()? {
        "deny" => {
            out.insert("behavior".into(), json!("deny"));
            let note = decision["message"].as_str().unwrap_or("").trim();
            let note = if note.is_empty() {
                "Denied by the user from the Perch island."
            } else {
                note
            };
            out.insert("message".into(), json!(note));
        }
        behavior @ ("allow" | "remember") => {
            out.insert("behavior".into(), json!("allow"));
            let input = &payload["tool_input"];
            if agent == "claude" {
                match payload["tool_name"].as_str().unwrap_or("") {
                    "AskUserQuestion" => {
                        let answers = decision["answers"].as_object().filter(|a| !a.is_empty())?;
                        let mut updated = input.as_object()?.clone();
                        updated.insert("answers".into(), Value::Object(answers.clone()));
                        out.insert("updatedInput".into(), Value::Object(updated));
                    }
                    "ExitPlanMode" => {
                        out.insert("updatedInput".into(), input.clone());
                    }
                    _ => {}
                }
                if behavior == "remember" {
                    // Never more than this session, whatever the agent suggested.
                    let mut rules = payload["permission_suggestions"].as_array()?.clone();
                    for rule in &mut rules {
                        rule.as_object_mut()?
                            .insert("destination".into(), json!("session"));
                    }
                    out.insert("updatedPermissions".into(), Value::Array(rules));
                }
            }
        }
        _ => return None,
    }
    let out = json!({
        "hookSpecificOutput": { "hookEventName": "PermissionRequest", "decision": out }
    });
    Some(out.to_string())
}

/// Turns the daemon's reply into the hook output that hands the queued
/// instructions to the agent.
pub fn delivery_output(event: &str, reply: &Value) -> Option<String> {
    let items: Vec<&str> = reply["items"]
        .as_array()?
        .iter()
        .filter_map(|i| i.as_str())
        .collect();
    if items.is_empty() {
        return None;
    }
    let text = format!(
        "New instruction from the user, sent from the Perch island. Follow it now:\n- {}",
        items.join("\n- ")
    );
    let out = if event == "Stop" {
        // Only blocking the stop makes the agent continue with the instruction.
        json!({ "decision": "block", "reason": text })
    } else {
        json!({
            "hookSpecificOutput": { "hookEventName": event, "additionalContext": text }
        })
    };
    Some(out.to_string())
}

/// The account limits in a status line payload.
pub fn usage(payload: &Value) -> Option<Value> {
    let window = |name: &str| {
        let w = &payload["rate_limits"][name];
        let used = w["used_percentage"].as_f64()?;
        Some(json!({ "used": used, "resets": w["resets_at"].as_i64().unwrap_or(0) }))
    };
    let (five, seven) = (window("five_hour"), window("seven_day"));
    if five.is_none() && seven.is_none() {
        return None;
    }
    Some(json!({ "five_hour": five, "seven_day": seven }))
}

/// The status line for users who do not have their own.
pub fn status_text(payload: &Value) -> String {
    let mut parts = Vec::new();
    if let Some(model) = payload["model"]["display_name"].as_str() {
        parts.push(model.to_string());
    }
    let mut percent = |label: &str, v: &Value| {
        if let Some(p) = v.as_f64() {
            parts.push(format!("{label} {p:.0}%"));
        }
    };
    percent("ctx", &payload["context_window"]["used_percentage"]);
    percent(
        "5h",
        &payload["rate_limits"]["five_hour"]["used_percentage"],
    );
    percent(
        "7d",
        &payload["rate_limits"]["seven_day"]["used_percentage"],
    );
    parts.join(" · ")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_line_collapses_and_shortens() {
        assert_eq!(one_line(" a\n  b ", 10), "a b");
        assert_eq!(one_line("ééééé", 5), "ééééé");
        assert_eq!(one_line("éééééé", 5), "éééé…");
    }

    #[test]
    fn tool_summaries() {
        let sum = |tool: &str, input: Value| {
            tool_summary(&json!({ "tool_name": tool, "tool_input": input }))
        };
        assert_eq!(
            sum("Edit", json!({ "file_path": "/a/b.rs" })),
            "Edit · b.rs"
        );
        assert_eq!(sum("Bash", json!({ "command": "ls\n -l" })), "Bash · ls -l");
        assert_eq!(
            sum("WebFetch", json!({ "url": "https://example.org/x" })),
            "WebFetch · example.org"
        );
        assert_eq!(sum("Todo", json!({})), "Todo");
        assert_eq!(sum("", json!({ "path": "src" })), "src");
    }

    #[test]
    fn events_map_to_states() {
        let state = |v: Value| auto_state(&v).map(|(s, _)| s);
        let event = |name: &str| json!({ "hook_event_name": name });
        let note =
            |kind: &str| json!({ "hook_event_name": "Notification", "notification_type": kind });
        assert_eq!(state(event("SessionStart")), Some("idle"));
        assert_eq!(state(event("StopFailure")), Some("error"));
        assert_eq!(state(event("Notification")), Some("waiting"));
        assert_eq!(state(note("idle_prompt")), Some("idle"));
        assert_eq!(state(note("permission_prompt")), Some("waiting"));
        assert_eq!(state(note("auth_success")), None);
        assert_eq!(state(event("TaskCreated")), None);
        assert_eq!(state(Value::Null), None);
    }

    #[test]
    fn permission_question_and_plan() {
        let a = ask(&json!({
            "tool_name": "Bash", "tool_input": { "command": "rm -r x", "description": "Clean" },
            "permission_suggestions": [{ "type": "addRules" }]
        }));
        assert_eq!(
            (a["kind"].as_str(), a["can_remember"].as_bool()),
            (Some("permission"), Some(true))
        );
        assert_eq!(a["body"], "rm -r x\n\n# Clean");

        let a = ask(&json!({ "tool_name": "Edit", "tool_input": {
            "file_path": "/f", "old_string": "a\nb", "new_string": "c" } }));
        assert_eq!(a["body"], "/f\n- a\n- b\n+ c");
        assert_eq!(a["can_remember"], false);

        let a = ask(&json!({ "tool_name": "AskUserQuestion", "tool_input": {
            "questions": [{ "question": "Which?", "options": [{ "label": "A" }] }] } }));
        assert_eq!(
            (a["kind"].as_str(), a["title"].as_str()),
            (Some("question"), Some("Which?"))
        );
        assert_eq!(a["questions"][0]["options"][0]["label"], "A");

        let a = ask(&json!({ "tool_name": "ExitPlanMode", "tool_input": { "plan": "1. x" } }));
        assert_eq!(
            (a["kind"].as_str(), a["body"].as_str()),
            (Some("plan"), Some("1. x"))
        );
    }

    fn decide(agent: &str, payload: &Value, decision: Value) -> Option<Value> {
        let out = decision_output(agent, payload, &decision)?;
        let out: Value = serde_json::from_str(&out).unwrap();
        assert_eq!(
            out["hookSpecificOutput"]["hookEventName"],
            "PermissionRequest"
        );
        Some(out["hookSpecificOutput"]["decision"].clone())
    }

    #[test]
    fn decisions() {
        let p = json!({
            "tool_name": "Bash", "tool_input": { "command": "ls" },
            "permission_suggestions": [{ "type": "addRules", "destination": "userSettings" }]
        });
        assert_eq!(decide("claude", &p, Value::Null), None);
        assert_eq!(
            decide("claude", &p, json!({ "behavior": "nonsense" })),
            None
        );
        assert_eq!(
            decide("claude", &p, json!({ "behavior": "allow" })),
            Some(json!({ "behavior": "allow" }))
        );
        let d = decide("claude", &p, json!({ "behavior": "remember" })).unwrap();
        assert_eq!(d["updatedPermissions"][0]["destination"], "session");
        let d = decide("codex", &p, json!({ "behavior": "remember" })).unwrap();
        assert_eq!(d, json!({ "behavior": "allow" }));
        let d = decide("claude", &p, json!({ "behavior": "deny", "message": "no" })).unwrap();
        assert_eq!(d, json!({ "behavior": "deny", "message": "no" }));
    }

    #[test]
    fn question_answers_are_added_to_the_input() {
        let p = json!({ "tool_name": "AskUserQuestion", "tool_input": {
            "questions": [{ "question": "Which?" }] } });
        let d = decide(
            "claude",
            &p,
            json!({ "behavior": "allow", "answers": { "Which?": "A" } }),
        );
        let d = d.unwrap();
        assert_eq!(d["updatedInput"]["answers"]["Which?"], "A");
        assert_eq!(d["updatedInput"]["questions"][0]["question"], "Which?");
        // Allowing without an answer would send an empty one.
        assert_eq!(decide("claude", &p, json!({ "behavior": "allow" })), None);
    }

    #[test]
    fn instructions_become_hook_output() {
        assert_eq!(delivery_output("Stop", &json!({ "items": [] })), None);
        assert_eq!(delivery_output("Stop", &Value::Null), None);
        let out = delivery_output("Stop", &json!({ "items": ["a", "b"] })).unwrap();
        assert!(out.starts_with(r#"{"decision":"block","reason":"New instruction"#));
        assert!(out.ends_with(r#"now:\n- a\n- b"}"#));
        let out = delivery_output("PostToolUse", &json!({ "items": ["a"] })).unwrap();
        assert!(out.contains(r#""hookEventName":"PostToolUse""#));
    }

    #[test]
    fn limits_and_status_line() {
        let p = json!({
            "model": { "display_name": "Opus" },
            "context_window": { "used_percentage": 41.6 },
            "rate_limits": { "five_hour": { "used_percentage": 23.5, "resets_at": 7 } }
        });
        let u = usage(&p).unwrap();
        assert_eq!(u["five_hour"], json!({ "used": 23.5, "resets": 7 }));
        assert!(u["seven_day"].is_null());
        assert_eq!(status_text(&p), "Opus · ctx 42% · 5h 24%");
        assert_eq!(usage(&json!({})), None);
        assert_eq!(
            status_text(&json!({ "context_window": { "used_percentage": null } })),
            ""
        );
    }
}
