//! Messages on the socket. Every message is one JSON object per line.

use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum State {
    Idle,
    Thinking,
    Tool,
    Waiting,
    Error,
    Done,
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Delivery {
    Queued,
    Delivered,
    Failed,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct LogItem {
    pub t: u64,
    pub state: State,
    pub detail: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Instruction {
    pub id: u64,
    pub t: u64,
    pub text: String,
    pub status: Delivery,
    #[serde(default)]
    pub via: String,
}

/// Something the agent wants the user to decide.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Ask {
    #[serde(default)]
    pub id: u64,
    /// `permission`, `question` or `plan`.
    pub kind: String,
    #[serde(default)]
    pub title: String,
    /// What the agent wants to do: the command, the diff or the plan text.
    #[serde(default)]
    pub body: String,
    /// The questions of a `question`.
    #[serde(default)]
    pub questions: Value,
    /// Whether "allow for this session" can be offered.
    #[serde(default)]
    pub can_remember: bool,
    /// Identifies the tool call, so that its completion withdraws the question.
    #[serde(default)]
    pub sig: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Session {
    pub agent: String,
    pub session: String,
    pub state: State,
    #[serde(default)]
    pub detail: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub pid: Option<u32>,
    #[serde(default)]
    pub project: String,
    /// The user's last prompt.
    #[serde(default)]
    pub prompt: String,
    /// The agent's last answer.
    #[serde(default)]
    pub reply: String,
    // The fields below belong to the daemon; values sent by a client are ignored.
    #[serde(default)]
    pub started: u64,
    #[serde(default)]
    pub since: u64,
    #[serde(default)]
    pub tools: u32,
    #[serde(default)]
    pub subagents: u32,
    #[serde(default)]
    pub log: Vec<LogItem>,
    #[serde(default)]
    pub inbox: Vec<Instruction>,
    #[serde(default)]
    pub asks: Vec<Ask>,
}

#[derive(Deserialize)]
pub struct EventMsg {
    #[serde(flatten)]
    pub session: Session,
    /// Set when a tool call finished, see [`Ask::sig`].
    #[serde(default)]
    pub sig: String,
}

#[derive(Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum Incoming {
    Event(Box<EventMsg>),
    End {
        agent: String,
        session: String,
    },
    /// A subagent was started (`1`) or has finished (`-1`).
    Subagent {
        agent: String,
        session: String,
        delta: i32,
    },
    /// Ask the user; the connection stays open until there is a decision.
    Ask {
        agent: String,
        session: String,
        #[serde(default)]
        pid: Option<u32>,
        #[serde(default)]
        project: String,
        ask: Ask,
    },
    /// Account limits reported by an agent.
    Usage {
        agent: String,
        usage: Value,
    },
    /// Fetch the queued instructions of a session (used by the agent's hook).
    Take {
        agent: String,
        session: String,
    },
    Subscribe {
        /// Whether this subscriber can answer questions.
        #[serde(default)]
        answers: bool,
    },

    // Only accepted from the island, see `trusted` in main.rs.
    /// Send a text instruction to an agent.
    Instruct {
        agent: String,
        session: String,
        text: String,
    },
    /// Answer a prompt in the agent's terminal: `enter` allows, `escape` denies.
    Key {
        agent: String,
        session: String,
        key: String,
    },
    /// Answer an [`Ask`]. A null decision hands it back to the terminal.
    Answer {
        agent: String,
        session: String,
        id: u64,
        decision: Value,
    },
    Dismiss {
        agent: String,
        session: String,
    },
}
