//! All live sessions and the questions that wait for an answer.

use std::collections::{BTreeMap, HashMap};
use std::path::Path;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use serde_json::{json, Value};
use tokio::sync::{oneshot, watch};

use crate::proto::{Ask, Delivery, Instruction, LogItem, Session, State};

const MAX_LOG: usize = 40;
const MAX_INBOX: usize = 8;
const MAX_ASKS: usize = 16;
const MAX_INSTRUCTION_CHARS: usize = 2000;
/// Sessions without a pid are dropped after this long without an event.
const STALE_AFTER: Duration = Duration::from_secs(2 * 60 * 60);
/// Finished sessions whose process is unknown stay visible for this long.
const DONE_LINGER: Duration = Duration::from_secs(10 * 60);

pub type Key = (String, String);

struct Entry {
    session: Session,
    seen: Instant,
}

pub struct Hub {
    tx: watch::Sender<String>,
    sessions: BTreeMap<Key, Entry>,
    usage: BTreeMap<String, Value>,
    answers: HashMap<u64, oneshot::Sender<Value>>,
    /// Connected subscribers that can answer questions.
    pub answerers: usize,
    next_id: u64,
}

pub fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_millis() as u64)
}

impl Hub {
    pub fn new() -> Self {
        let mut hub = Hub {
            tx: watch::Sender::new(String::new()),
            sessions: BTreeMap::new(),
            usage: BTreeMap::new(),
            answers: HashMap::new(),
            answerers: 0,
            next_id: 1,
        };
        hub.publish();
        hub
    }

    /// Restores the sessions of a previous run. Their processes must still be alive
    /// and their questions are gone, because the asking hook lost its connection.
    pub fn restore(&mut self, text: &str) {
        let Ok(saved) = serde_json::from_str::<Value>(text) else {
            return;
        };
        let list: Vec<Session> =
            serde_json::from_value(saved["sessions"].clone()).unwrap_or_default();
        for mut s in list {
            if !s.pid.is_some_and(alive) {
                continue;
            }
            if !s.asks.is_empty() {
                s.asks.clear();
                s.state = State::Thinking;
            }
            let top = s.inbox.iter().map(|i| i.id + 1).max().unwrap_or(1);
            self.next_id = self.next_id.max(top);
            self.sessions.insert(
                (s.agent.clone(), s.session.clone()),
                Entry {
                    session: s,
                    seen: Instant::now(),
                },
            );
        }
        if let Ok(usage) = serde_json::from_value(saved["usage"].clone()) {
            self.usage = usage;
        }
        self.publish();
    }

    pub fn subscribe(&self) -> watch::Receiver<String> {
        self.tx.subscribe()
    }

    pub fn snapshot(&self) -> String {
        self.tx.borrow().clone()
    }

    fn publish(&mut self) {
        let list: Vec<&Session> = self.sessions.values().map(|e| &e.session).collect();
        let text = json!({ "type": "snapshot", "sessions": list, "usage": self.usage });
        self.tx.send_replace(text.to_string());
    }

    pub fn upsert(&mut self, mut s: Session, finished_sig: &str) {
        let now = now_ms();
        let key = (s.agent.clone(), s.session.clone());
        let mut dropped = Vec::new();

        if let Some(Entry { session: old, .. }) = self.sessions.remove(&key) {
            s.asks = old.asks;
            // A new turn or a finished tool means the question was settled elsewhere.
            let settled =
                matches!(s.state, State::Idle | State::Done | State::Error) || !s.prompt.is_empty();
            s.asks.retain(|a| {
                let keep = !settled && (finished_sig.is_empty() || a.sig != finished_sig);
                if !keep {
                    dropped.push(a.id);
                }
                keep
            });
            if !s.asks.is_empty() {
                // Parallel work goes on, but the user is still needed.
                s.state = State::Waiting;
                s.detail = s.asks[0].title.clone();
            }
            s.started = old.started;
            s.since = if old.state == s.state { old.since } else { now };
            s.tools = old.tools;
            s.subagents = if s.state == State::Idle {
                0
            } else {
                old.subagents
            };
            s.log = old.log;
            s.inbox = old.inbox;
            s.pid = s.pid.or(old.pid);
            if s.project.is_empty() {
                s.project = old.project;
            }
            if s.prompt.is_empty() {
                s.prompt = old.prompt;
                if s.reply.is_empty() {
                    s.reply = old.reply;
                }
            }
        } else {
            s.started = now;
            s.since = now;
            s.tools = 0;
            s.subagents = 0;
            s.log = Vec::new();
            s.inbox = Vec::new();
            s.asks = Vec::new();
        }
        if s.state == State::Tool {
            s.tools += 1;
        }
        push_log(&mut s, now);

        self.sessions.insert(
            key,
            Entry {
                session: s,
                seen: Instant::now(),
            },
        );
        for id in dropped {
            self.answers.remove(&id);
        }
        self.publish();
    }

    pub fn remove(&mut self, key: &Key) {
        if let Some(entry) = self.sessions.remove(key) {
            for ask in entry.session.asks {
                self.answers.remove(&ask.id);
            }
            self.publish();
        }
    }

    pub fn subagent(&mut self, key: &Key, delta: i32) {
        if let Some(e) = self.sessions.get_mut(key) {
            e.session.subagents = e.session.subagents.saturating_add_signed(delta);
            e.seen = Instant::now();
            self.publish();
        }
    }

    pub fn set_usage(&mut self, agent: String, usage: Value) {
        if self.usage.get(&agent) != Some(&usage) {
            self.usage.insert(agent, usage);
            self.publish();
        }
    }

    /// Registers a question. `None` means that nobody can answer it here.
    pub fn ask(
        &mut self,
        key: &Key,
        pid: Option<u32>,
        project: String,
        mut ask: Ask,
    ) -> Option<(u64, oneshot::Receiver<Value>)> {
        if self.answerers == 0 {
            return None;
        }
        if !self.sessions.contains_key(key) {
            self.upsert(
                Session {
                    agent: key.0.clone(),
                    session: key.1.clone(),
                    state: State::Thinking,
                    detail: String::new(),
                    pid,
                    project,
                    prompt: String::new(),
                    reply: String::new(),
                    started: 0,
                    since: 0,
                    tools: 0,
                    subagents: 0,
                    log: Vec::new(),
                    inbox: Vec::new(),
                    asks: Vec::new(),
                },
                "",
            );
        }
        let entry = self.sessions.get_mut(key)?;
        if entry.session.asks.len() >= MAX_ASKS {
            return None;
        }
        let id = self.next_id;
        self.next_id += 1;
        ask.id = id;
        let s = &mut entry.session;
        s.asks.push(ask);
        let now = now_ms();
        if s.state != State::Waiting {
            s.since = now;
        }
        s.state = State::Waiting;
        s.detail = s.asks[0].title.clone();
        push_log(s, now);
        entry.seen = Instant::now();
        let (tx, rx) = oneshot::channel();
        self.answers.insert(id, tx);
        self.publish();
        Some((id, rx))
    }

    /// Takes a question off the list, answered or not.
    pub fn close_ask(&mut self, key: &Key, id: u64) -> Option<oneshot::Sender<Value>> {
        if let Some(e) = self.sessions.get_mut(key) {
            let s = &mut e.session;
            let before = s.asks.len();
            s.asks.retain(|a| a.id != id);
            if s.asks.len() != before {
                if let Some(next) = s.asks.first() {
                    s.detail = next.title.clone();
                } else if s.state == State::Waiting {
                    s.state = State::Thinking;
                    s.detail.clear();
                    s.since = now_ms();
                }
                self.publish();
            }
        }
        self.answers.remove(&id)
    }

    pub fn answer(&mut self, key: &Key, id: u64, decision: Value) {
        let known = self
            .sessions
            .get(key)
            .is_some_and(|e| e.session.asks.iter().any(|a| a.id == id));
        if !known {
            return;
        }
        if let Some(tx) = self.close_ask(key, id) {
            let _ = tx.send(decision);
        }
    }

    /// Adds a queued instruction. Returns the agent's pid, the instruction id and
    /// the cleaned text, or `None` if the text is empty or the session is unknown.
    pub fn add_instruction(&mut self, key: &Key, text: &str) -> Option<(Option<u32>, u64, String)> {
        let text: String = text
            .chars()
            .filter(|c| *c == '\n' || !c.is_control())
            .take(MAX_INSTRUCTION_CHARS)
            .collect();
        let text = text.trim().to_string();
        if text.is_empty() {
            return None;
        }
        let session = &mut self.sessions.get_mut(key)?.session;
        let id = self.next_id;
        self.next_id += 1;
        session.inbox.push(Instruction {
            id,
            t: now_ms(),
            text: text.clone(),
            status: Delivery::Queued,
            via: String::new(),
        });
        if session.inbox.len() > MAX_INBOX {
            session.inbox.remove(0);
        }
        let pid = session.pid;
        self.publish();
        Some((pid, id, text))
    }

    pub fn set_delivery(&mut self, key: &Key, id: u64, status: Delivery, via: &str) {
        let Some(entry) = self.sessions.get_mut(key) else {
            return;
        };
        let Some(item) = entry.session.inbox.iter_mut().find(|i| i.id == id) else {
            return;
        };
        item.status = status;
        item.via = via.to_string();
        self.publish();
    }

    /// Hands out all queued instructions and marks them as delivered by the hook.
    pub fn take(&mut self, key: &Key) -> Vec<String> {
        let Some(entry) = self.sessions.get_mut(key) else {
            return Vec::new();
        };
        let mut items = Vec::new();
        for item in &mut entry.session.inbox {
            if item.status == Delivery::Queued {
                item.status = Delivery::Delivered;
                item.via = "hook".to_string();
                items.push(item.text.clone());
            }
        }
        if !items.is_empty() {
            self.publish();
        }
        items
    }

    /// Drops sessions whose process is gone, stale ones and finished ones.
    pub fn sweep(&mut self) {
        let gone: Vec<Key> = self
            .sessions
            .iter()
            .filter(|(_, e)| {
                let age = e.seen.elapsed();
                match e.session.pid {
                    Some(pid) => !alive(pid),
                    None => {
                        age > STALE_AFTER || (e.session.state == State::Done && age > DONE_LINGER)
                    }
                }
            })
            .map(|(k, _)| k.clone())
            .collect();
        for key in gone {
            self.remove(&key);
        }
    }

    #[cfg(test)]
    pub fn get(&self, key: &Key) -> &Session {
        &self.sessions[key].session
    }

    #[cfg(test)]
    pub fn len(&self) -> usize {
        self.sessions.len()
    }
}

fn alive(pid: u32) -> bool {
    Path::new(&format!("/proc/{pid}")).exists()
}

fn push_log(s: &mut Session, now: u64) {
    let last = s.log.last();
    let changed = last.is_none_or(|l| l.state != s.state || l.detail != s.detail);
    // Agents go back to "thinking" after every tool call; that is not worth a line.
    let noise = s.state == State::Thinking
        && s.detail.is_empty()
        && last.is_some_and(|l| matches!(l.state, State::Tool | State::Waiting));
    if noise || !(changed || s.state == State::Tool) {
        return;
    }
    s.log.push(LogItem {
        t: now,
        state: s.state,
        detail: s.detail.clone(),
    });
    if s.log.len() > MAX_LOG {
        s.log.remove(0);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn event(state: State, detail: &str) -> Session {
        serde_json::from_value(json!({
            "agent": "claude", "session": "s1", "state": state, "detail": detail
        }))
        .unwrap()
    }

    fn key() -> Key {
        ("claude".into(), "s1".into())
    }

    fn ask(sig: &str) -> Ask {
        serde_json::from_value(json!({ "kind": "permission", "title": "Bash", "sig": sig }))
            .unwrap()
    }

    fn hub_with_ui() -> Hub {
        let mut hub = Hub::new();
        hub.answerers = 1;
        hub.upsert(event(State::Thinking, ""), "");
        hub
    }

    #[test]
    fn log_skips_repeats_and_thinking_after_a_tool() {
        let mut hub = Hub::new();
        for (st, d) in [
            (State::Thinking, "hi"),
            (State::Thinking, "hi"),
            (State::Tool, "Bash"),
            (State::Tool, "Bash"),
            (State::Thinking, ""),
        ] {
            hub.upsert(event(st, d), "");
        }
        assert_eq!(hub.get(&key()).tools, 2);
        assert_eq!(hub.get(&key()).log.len(), 3);
    }

    #[test]
    fn log_and_inbox_are_bounded() {
        let mut hub = Hub::new();
        for i in 0..100 {
            hub.upsert(event(State::Tool, &i.to_string()), "");
            hub.add_instruction(&key(), "go");
        }
        let s = hub.get(&key());
        assert_eq!(s.log.len(), MAX_LOG);
        assert_eq!(s.log[0].detail, "60");
        assert_eq!(s.inbox.len(), MAX_INBOX);
    }

    #[test]
    fn project_prompt_and_reply_survive_events_without_them() {
        let mut hub = Hub::new();
        let mut first = event(State::Thinking, "");
        first.project = "perch".into();
        first.prompt = "do it".into();
        hub.upsert(first, "");
        let mut done = event(State::Done, "");
        done.reply = "did it".into();
        hub.upsert(done, "");
        hub.upsert(event(State::Idle, ""), "");
        let s = hub.get(&key());
        assert_eq!(
            (s.project.as_str(), s.prompt.as_str(), s.reply.as_str()),
            ("perch", "do it", "did it")
        );
        // A new prompt makes the old answer obsolete.
        let mut next = event(State::Thinking, "");
        next.prompt = "more".into();
        hub.upsert(next, "");
        assert_eq!(hub.get(&key()).reply, "");
    }

    #[test]
    fn instructions_are_cleaned_and_taken_once() {
        let mut hub = Hub::new();
        assert!(hub.add_instruction(&key(), "no session").is_none());
        hub.upsert(event(State::Idle, ""), "");
        assert!(hub.add_instruction(&key(), " \u{7} ").is_none());
        let (_, _, text) = hub.add_instruction(&key(), " a\u{1b}b\nc ").unwrap();
        assert_eq!(text, "ab\nc");
        assert_eq!(hub.take(&key()), vec!["ab\nc"]);
        assert!(hub.take(&key()).is_empty());
    }

    #[test]
    fn sweep_drops_sessions_of_dead_processes() {
        let mut hub = Hub::new();
        let mut dead = event(State::Idle, "");
        dead.pid = Some(u32::MAX);
        hub.upsert(dead, "");
        hub.sweep();
        assert_eq!(hub.len(), 0);
    }

    #[test]
    fn nobody_to_answer() {
        let mut hub = Hub::new();
        hub.upsert(event(State::Thinking, ""), "");
        assert!(hub.ask(&key(), None, String::new(), ask("x")).is_none());
        assert_eq!(hub.get(&key()).state, State::Thinking);
    }

    #[test]
    fn answers_reach_the_asker_once() {
        let mut hub = hub_with_ui();
        let (id, mut rx) = hub.ask(&key(), None, String::new(), ask("x")).unwrap();
        assert_eq!(hub.get(&key()).state, State::Waiting);
        hub.answer(&key(), id + 1, json!("wrong id"));
        assert!(rx.try_recv().is_err());
        hub.answer(&("codex".into(), "s1".into()), id, json!("wrong session"));
        assert!(rx.try_recv().is_err());
        hub.answer(&key(), id, json!({ "behavior": "allow" }));
        assert_eq!(rx.try_recv().unwrap()["behavior"], "allow");
        assert_eq!(hub.get(&key()).state, State::Thinking);
    }

    #[test]
    fn parallel_work_keeps_the_question_but_its_own_tool_settles_it() {
        let mut hub = hub_with_ui();
        let (_, mut rx) = hub.ask(&key(), None, String::new(), ask("x")).unwrap();
        hub.upsert(event(State::Tool, "Read"), "");
        hub.upsert(event(State::Thinking, ""), "other");
        assert_eq!(hub.get(&key()).state, State::Waiting);
        hub.upsert(event(State::Thinking, ""), "x");
        assert_eq!(hub.get(&key()).state, State::Thinking);
        assert!(matches!(
            rx.try_recv(),
            Err(oneshot::error::TryRecvError::Closed)
        ));
    }

    #[test]
    fn a_finished_turn_withdraws_questions() {
        let mut hub = hub_with_ui();
        hub.ask(&key(), None, String::new(), ask("x")).unwrap();
        hub.upsert(event(State::Done, ""), "");
        assert!(hub.get(&key()).asks.is_empty());
    }

    #[test]
    fn restore_keeps_live_processes_only() {
        let mut hub = hub_with_ui();
        let mut live = event(State::Thinking, "");
        live.pid = Some(std::process::id());
        hub.upsert(live, "");
        hub.ask(&key(), None, String::new(), ask("x")).unwrap();
        let mut dead = event(State::Thinking, "");
        dead.session = "s2".into();
        dead.pid = Some(u32::MAX);
        hub.upsert(dead, "");

        let mut next = Hub::new();
        next.restore(&hub.snapshot());
        next.restore("not json");
        assert_eq!(next.len(), 1);
        assert!(next.get(&key()).asks.is_empty());
        assert_eq!(next.get(&key()).state, State::Thinking);
    }

    #[test]
    fn subagents_never_go_below_zero() {
        let mut hub = hub_with_ui();
        hub.subagent(&key(), 1);
        hub.subagent(&key(), -1);
        hub.subagent(&key(), -1);
        assert_eq!(hub.get(&key()).subagents, 0);
    }
}
