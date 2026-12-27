//! The agents Jill can think with, their models, and which one the user chose.

use crate::acp::Acp;
use crate::claude::Claude;
use crate::codex::Codex;
use crate::hub::Hub;
use crate::ollama::Ollama;
use crate::pi::Pi;
use anyhow::{Context, Result};
use serde_json::{Value, json};
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::{SystemTime, UNIX_EPOCH};

pub struct Agent {
    pub id: &'static str,
    pub name: &'static str,
    program: &'static str,
    /// Its own file tools, which can be opened for one request. Empty when it
    /// would then use some of them without asking.
    pub own: &'static str,
}

pub const AGENTS: &[Agent] = &[
    Agent { id: "claude", name: "Claude", program: "claude", own: "Write, Edit and NotebookEdit" },
    Agent { id: "codex", name: "Codex", program: "codex", own: "apply_patch" },
    Agent { id: "opencode", name: "OpenCode", program: "opencode", own: "write, edit or patch" },
    Agent { id: "agy", name: "Antigravity", program: "agy", own: "" },
    Agent { id: "pi", name: "Pi", program: "pi", own: "" },
    Agent { id: "ollama", name: "Ollama", program: "ollama", own: "" },
];

#[derive(Clone, Debug, PartialEq)]
pub struct Model {
    pub id: String,
    pub name: String,
    /// How hard it can be told to think, least first.
    pub efforts: Vec<String>,
}

/// The strings in a list, or in one key of the objects in it.
pub fn strings(list: &Value, key: &str) -> Vec<String> {
    let list = list.as_array().into_iter().flatten();
    list.filter_map(|v| v.as_str().or(v[key].as_str())).map(Into::into).collect()
}

/// One conversation with an agent.
pub trait Mind {
    /// Sends one message and works until it has been answered.
    fn turn(&mut self, message: &str, hub: &Hub) -> Result<String>;
    /// Ends the next turn from another thread.
    fn interrupt(&self) -> Box<dyn Fn() + Send>;
    /// The models it offers, as it said when it started.
    fn models(&self) -> &[Model];
    /// The name of the one in use, where it is known already.
    fn model(&self) -> String;
}

/// What an agent needs to start.
pub struct Start<'a> {
    pub agent: &'static Agent,
    /// Its own folder, which it works in.
    pub folder: PathBuf,
    /// How to start Jill's tools: command, args and env.
    pub tools: &'a Value,
    pub model: Option<String>,
    /// How hard to think. An agent that does not offer it goes by its own.
    pub effort: Option<String>,
    pub home: &'a Path,
}

impl Start<'_> {
    /// Writes a file only the user can read, since it may hold the key to the tools.
    pub fn write(&self, name: &str, content: &str) -> Result<PathBuf> {
        let path = self.folder.join(name);
        if let Some(folder) = path.parent() {
            std::fs::create_dir_all(folder)?;
        }
        crate::undo::write_whole(&path, content.as_bytes())?;
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600))?;
        Ok(path)
    }
}

pub fn agent(id: &str) -> Option<&'static Agent> {
    AGENTS.iter().find(|a| a.id == id)
}

fn on_path(program: &str) -> bool {
    std::env::var_os("PATH").is_some_and(|path| {
        std::env::split_paths(&path)
            .any(|d| d.join(program).metadata().is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0))
    })
}

impl Agent {
    pub fn installed(&self) -> bool {
        on_path(self.program)
    }
}

/// Starts an agent with the model and effort the user chose for it.
pub fn start(agent: &'static Agent, hub: &Hub, tools: &Value) -> Result<Box<dyn Mind>> {
    start_with(agent, chosen_for(&hub.home, "models", agent), true, hub, tools)
}

/// Starts an agent with an explicit model and whether its own file tool may be opened.
pub fn start_with(
    agent: &'static Agent,
    model: Option<String>,
    own: bool,
    hub: &Hub,
    tools: &Value,
) -> Result<Box<dyn Mind>> {
    let folder = hub.root.join("agent").join(agent.id);
    std::fs::create_dir_all(&folder)?;
    let mut tools = tools.clone();
    if own && !agent.own.is_empty() {
        tools["env"]["JILL_OWN"] = "1".into();
    }
    let start =
        Start { agent, folder, tools: &tools, model, effort: chosen_for(&hub.home, "efforts", agent), home: &hub.home };
    Ok(match agent.id {
        "claude" => Box::new(Claude::start(&start)?),
        "codex" => Box::new(Codex::start(&start)?),
        "opencode" | "agy" => Box::new(Acp::start(&start)?),
        "ollama" => Box::new(Ollama::start(&start)?),
        _ => Box::new(Pi::start(&start)?),
    })
}

// The user's choice

fn choice_file(home: &Path) -> PathBuf {
    home.join(".config/anarchy/jill.json")
}

fn read_json(path: &Path) -> Value {
    std::fs::read(path).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or(Value::Null)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AskMode {
    Major,
    Strict,
    Loose,
}

pub fn screen_tools(home: &Path) -> (bool, bool) {
    let choice = read_json(&choice_file(home));
    let screen = choice["screen"] == true;
    (screen, screen && choice["hands"] == true)
}

pub fn keep_listening(home: &Path) -> bool {
    read_json(&choice_file(home))["keep_listening"].as_bool().unwrap_or(true)
}

pub fn approve_aloud(home: &Path) -> bool {
    read_json(&choice_file(home))["approve_aloud"].as_bool().unwrap_or(true)
}

pub fn ask_mode(home: &Path) -> AskMode {
    match read_json(&choice_file(home))["ask"].as_str() {
        Some("strict") => AskMode::Strict,
        Some("loose") => AskMode::Loose,
        _ => AskMode::Major,
    }
}

pub fn memory_enabled(home: &Path) -> bool {
    read_json(&choice_file(home))["memory"].as_bool().unwrap_or(true)
}

pub fn memory_ask(home: &Path) -> bool {
    read_json(&choice_file(home))["memory_ask"].as_bool().unwrap_or(true)
}

pub fn history_days(home: &Path) -> i64 {
    let days = read_json(&choice_file(home))["history_days"].as_i64();
    days.filter(|d| [0, 30, 90, 365].contains(d)).unwrap_or(90)
}

/// Every installed supported agent, with which one is currently chosen.
pub fn list_agents(home: &Path) -> (Option<&'static str>, Vec<Value>) {
    let active = chosen(home).map(|a| a.id);
    let agents = AGENTS
        .iter()
        .filter(|a| a.installed())
        .map(|a| json!({"id": a.id, "name": a.name, "chosen": active == Some(a.id)}))
        .collect();
    (active, agents)
}

/// The agent the user picked, or else their default agent where it is one of
/// these.
pub fn chosen(home: &Path) -> Option<&'static Agent> {
    let picked = read_json(&choice_file(home));
    let default = std::fs::read_to_string(home.join(".config/anarchy/defaults/agent")).unwrap_or_default();
    [picked["agent"].as_str().unwrap_or_default(), default.trim()]
        .into_iter()
        .find_map(|id| agent(id).filter(|a| a.installed()))
}

/// What the user picked for an agent out of its "models" or "efforts". Without
/// a pick, the agent uses its own.
fn chosen_for(home: &Path, what: &str, agent: &Agent) -> Option<String> {
    read_json(&choice_file(home))[what][agent.id].as_str().map(str::to_owned)
}

pub fn chosen_effort(home: &Path, agent: &Agent) -> String {
    chosen_for(home, "efforts", agent).unwrap_or_default()
}

pub fn chosen_model(home: &Path, agent: &Agent) -> String {
    chosen_for(home, "models", agent).unwrap_or_default()
}

/// Saves the agent and, where given, its model and effort. An empty one goes
/// back to the agent's own.
pub fn choose(home: &Path, agent: &Agent, model: Option<&str>, effort: Option<&str>) -> Result<()> {
    let path = choice_file(home);
    let mut choice = read_json(&path);
    if !choice.is_object() {
        choice = json!({});
    }
    choice["agent"] = agent.id.into();
    for (what, pick) in [("models", model), ("efforts", effort)] {
        let Some(pick) = pick else { continue };
        if !choice[what].is_object() {
            choice[what] = json!({});
        }
        if pick.is_empty() {
            choice[what].as_object_mut().unwrap().remove(agent.id);
        } else {
            choice[what][agent.id] = pick.into();
        }
    }
    std::fs::create_dir_all(path.parent().context("no folder")?)?;
    crate::undo::write_whole(&path, format!("{}\n", serde_json::to_string_pretty(&choice)?).as_bytes())
}

// What each agent offers

/// How long a list of models is good for before the agent is asked again.
const FRESH: u64 = 24 * 3600;
static LOOKING: Mutex<()> = Mutex::new(());

fn now() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

fn models_file(root: &Path, agent: &Agent) -> PathBuf {
    root.join("agent").join(agent.id).join("models")
}

/// Keeps what an agent said it offers, so the card can show it at once.
pub fn keep_models(root: &Path, agent: &Agent, offers: Result<(&[Model], String)>) {
    let kept = match offers {
        Ok((models, using)) => {
            let models: Vec<Value> =
                models.iter().map(|m| json!({"id": m.id, "name": m.name, "efforts": m.efforts})).collect();
            json!({"made": now(), "models": models, "using": using})
        }
        Err(e) => json!({"made": 0, "models": [], "trouble": format!("{e:#}")}),
    };
    let path = models_file(root, agent);
    let _ = std::fs::create_dir_all(path.parent().unwrap_or(root));
    let _ = crate::undo::write_whole(&path, kept.to_string().as_bytes());
}

/// "GitHub Copilot / Claude Haiku 5.5": the card only has room for the model.
pub fn short(name: &str) -> &str {
    name.rsplit(" / ").next().unwrap_or(name)
}

/// What the card calls a model of an agent.
pub fn model_name(root: &Path, agent: &Agent, id: &str) -> String {
    let kept = read_json(&models_file(root, agent));
    let models = kept["models"].as_array().into_iter().flatten();
    let name = models.filter(|m| m["id"] == id).find_map(|m| m["name"].as_str());
    name.map_or(agent.name, short).to_owned()
}

/// Every installed agent with its models, for the card's list.
pub fn offers(hub: &Hub) -> Value {
    let now_with = chosen(&hub.home).map(|a| a.id);
    let agents: Vec<Value> = AGENTS
        .iter()
        .filter(|a| a.installed())
        .map(|a| {
            let kept = read_json(&models_file(&hub.root, a));
            json!({
                "id": a.id, "name": a.name, "models": kept["models"], "trouble": kept["trouble"],
                "model": chosen_for(&hub.home, "models", a), "effort": chosen_effort(&hub.home, a), "using": kept["using"], "known": !kept.is_null(),
            })
        })
        .collect();
    json!({"type": "minds", "agent": now_with, "agents": agents})
}

/// Asks the agents whose models are not known, all at once, telling the card as
/// each one answers.
pub fn look(hub: &Hub, tools: &Value) {
    hub.tell_card(&offers(hub));
    let Ok(_one) = LOOKING.try_lock() else { return };
    std::thread::scope(|threads| {
        for agent in AGENTS.iter().filter(|a| a.installed()) {
            let kept = read_json(&models_file(&hub.root, agent));
            if now().saturating_sub(kept["made"].as_u64().unwrap_or(0)) < FRESH {
                continue;
            }
            threads.spawn(move || {
                let mind = start(agent, hub, tools);
                keep_models(
                    &hub.root,
                    agent,
                    mind.as_ref().map(|m| (m.models(), m.model())).map_err(|e| anyhow::anyhow!("{e:#}")),
                );
                hub.tell_card(&offers(hub));
            });
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_choice_keeps_each_agents_model_and_what_else_is_there() {
        let home = std::env::temp_dir().join(format!("jill-minds-{}", std::process::id()));
        std::fs::create_dir_all(home.join(".config/anarchy")).unwrap();
        std::fs::write(choice_file(&home), r#"{"voice": true}"#).unwrap();
        choose(&home, agent("codex").unwrap(), Some("small"), Some("high")).unwrap();
        choose(&home, agent("claude").unwrap(), None, Some("max")).unwrap();
        choose(&home, agent("claude").unwrap(), None, Some("")).unwrap();
        let kept = read_json(&choice_file(&home));
        assert_eq!(
            kept,
            json!({"voice": true, "agent": "claude", "models": {"codex": "small"}, "efforts": {"codex": "high"}})
        );
        let _ = std::fs::remove_dir_all(home);
    }

    #[test]
    fn settings_default_safely_and_ignore_invalid_values() {
        let dir = tempfile::tempdir().unwrap();
        let home = dir.path();
        assert!(keep_listening(home));
        assert!(approve_aloud(home));
        assert_eq!(ask_mode(home), AskMode::Major);
        assert!(memory_enabled(home));
        assert!(memory_ask(home));
        assert_eq!(history_days(home), 90);

        std::fs::create_dir_all(home.join(".config/anarchy")).unwrap();
        std::fs::write(
            choice_file(home),
            r#"{"keep_listening": false, "approve_aloud": false, "ask": "strict", "memory": false, "memory_ask": false, "history_days": 0}"#,
        )
        .unwrap();
        assert!(!keep_listening(home));
        assert!(!approve_aloud(home));
        assert_eq!(ask_mode(home), AskMode::Strict);
        assert!(!memory_enabled(home));
        assert!(!memory_ask(home));
        assert_eq!(history_days(home), 0);

        std::fs::write(choice_file(home), r#"{"ask": "yolo", "history_days": 45}"#).unwrap();
        assert_eq!(ask_mode(home), AskMode::Major);
        assert_eq!(history_days(home), 90);
        std::fs::write(choice_file(home), r#"{"history_days": -1}"#).unwrap();
        assert_eq!(history_days(home), 90);
    }
}
