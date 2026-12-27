//! Codex as Jill's thinking, through its app server. It starts with a read-only
//! sandbox and without its shell, its apps and the user's own servers, so all
//! that is left to it is Jill's tools, the web and a patch tool that asks here.

use crate::hub::Hub;
use crate::minds::{Mind, Model, Start, strings};
use crate::own::Edits;
use crate::tools;
use crate::wire::{START, Wire};
use anyhow::{Context, Result, bail};
use serde_json::{Map, Value, json};
use std::collections::HashMap;
use std::process::Command;
use std::sync::{Arc, Mutex};

/// What it could otherwise act, read or reach other services with.
const OFF: &[&str] = &[
    "shell_tool",
    "unified_exec",
    "shell_snapshot",
    "code_mode_host",
    "apps",
    "plugins",
    "remote_plugin",
    "tool_suggest",
    "hooks",
    "browser_use",
    "browser_use_external",
    "in_app_browser",
    "computer_use",
    "image_generation",
    "view_image",
    "multi_agent",
    "goals",
    "sleep_tool",
    "skill_mcp_dependency_install",
];

const CALLS: &str = "\n- Jill's tools are the ones on the MCP server \"jill\". They work in every request, commands included: when you need one, call it, and never say you can't before you tried.\n";

pub struct Codex {
    wire: Wire,
    thread: String,
    models: Vec<Model>,
    model: String,
    pictures: bool,
    effort: String,
    /// The turn under way, for stopping it.
    turn: Arc<Mutex<Option<String>>>,
}

impl Codex {
    pub fn start(start: &Start) -> Result<Self> {
        let mut command = Command::new("codex");
        command.arg("app-server");
        let mut wire = Wire::start("Codex", command, &start.folder)?;
        let quiet = |_: &Wire, _: &Value| Ok(());
        let who = json!({"clientInfo": {"name": "jill", "title": "Jill", "version": env!("CARGO_PKG_VERSION")}});
        wire.call("initialize", who, START, quiet)?;
        wire.send(&json!({"jsonrpc": "2.0", "method": "initialized"}))?;

        // The user's own servers could act without passing Jill.
        let config = wire.call("config/read", json!({"cwd": start.folder}), START, quiet)?;
        let config = config["config"].as_object().context("Codex did not say how it is set up")?;
        let mut servers: Map<String, Value> = config
            .get("mcp_servers")
            .and_then(Value::as_object)
            .into_iter()
            .flat_map(|all| all.keys())
            .map(|name| (name.clone(), json!({"enabled": false})))
            .collect();
        let mut ours = start.tools.clone();
        ours["enabled"] = true.into();
        // The user may take minutes to answer a question.
        ours["tool_timeout_sec"] = 3600.into();
        servers.insert("jill".into(), ours);

        let off: Map<String, Value> = OFF.iter().map(|f| ((*f).to_owned(), false.into())).collect();
        let mut thread = json!({
            "cwd": start.folder, "sandbox": "read-only", "approvalPolicy": "untrusted", "ephemeral": true,
            "baseInstructions": format!("{}{CALLS}", include_str!("jill.md")),
            "config": {"features": off, "mcp_servers": servers, "web_search": "live", "project_doc_max_bytes": 0},
        });
        if let Some(model) = &start.model {
            thread["model"] = model.as_str().into();
        }
        let begun = wire.call("thread/start", thread, START, quiet)?;
        if begun["sandbox"]["type"] != "readOnly" {
            bail!("Codex would not start in its read-only sandbox, so Jill does not use it");
        }
        let id = begun["thread"]["id"].as_str().context("Codex did not start a conversation")?.to_owned();
        let using = begun["model"].as_str().or(start.model.as_deref()).unwrap_or_default().to_owned();

        let offers = wire.call("model/list", json!({}), START, quiet)?;
        let pictures = offers["data"]
            .as_array()
            .into_iter()
            .flatten()
            .find(|m| m["id"] == using || m["model"] == using)
            .is_some_and(|m| m["inputModalities"].as_array().is_some_and(|a| a.iter().any(|v| v == "image")));
        let models: Vec<Model> = offers["data"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|m| {
                Some(Model {
                    id: m["id"].as_str()?.into(),
                    name: m["displayName"].as_str()?.into(),
                    efforts: strings(&m["supportedReasoningEfforts"], "reasoningEffort"),
                })
            })
            .collect();
        let model = models.iter().find(|m| m.id == using).map_or(using.clone(), |m| m.name.clone());
        // An assistant on a desktop is worth more quick than thorough.
        let effort = start.effort.clone().filter(|e| models.iter().any(|m| m.id == using && m.efforts.contains(e)));
        let effort = effort.unwrap_or_else(|| "low".into());
        Ok(Self { wire, thread: id, models, model, pictures, effort, turn: Arc::default() })
    }

    fn work(&mut self, message: &str, hub: &Hub) -> Result<String> {
        hub.thinks_with(&self.model, self.pictures);
        let mut turn = Turn {
            hub,
            said: String::new(),
            item: String::new(),
            edits: Edits::new(hub),
            paths: HashMap::new(),
            over: None,
        };
        let begun = self.wire.call(
            "turn/start",
            json!({"threadId": self.thread, "effort": self.effort, "input": [{"type": "text", "text": message}]}),
            None,
            |wire, line| turn.hear(wire, line),
        )?;
        let id = begun["turn"]["id"].as_str().unwrap_or_default().to_owned();
        *self.turn.lock().unwrap_or_else(|b| b.into_inner()) = Some(id.clone());
        if hub.stopped() {
            // Stopped before there was a turn to name.
            self.wire.send(&stop(&self.thread, &id))?;
        }
        while turn.over.is_none() {
            let line = self.wire.next(None)?;
            turn.hear(&self.wire, &line)?;
        }
        if let Some(Err(why)) = turn.over
            && !hub.stopped()
        {
            bail!("Codex: {why}");
        }
        Ok(turn.said.trim().to_owned())
    }
}

fn stop(thread: &str, turn: &str) -> Value {
    json!({"jsonrpc": "2.0", "id": "stop", "method": "turn/interrupt", "params": {"threadId": thread, "turnId": turn}})
}

struct Turn<'a> {
    hub: &'a Hub,
    said: String,
    /// The message `said` belongs to; only the last one is the answer.
    item: String,
    edits: Edits<'a>,
    /// What each file change under way would touch, and how.
    paths: HashMap<String, (Vec<String>, String)>,
    over: Option<Result<(), String>>,
}

impl Turn<'_> {
    fn hear(&mut self, wire: &Wire, line: &Value) -> Result<()> {
        let (what, item) = (&line["params"], &line["params"]["item"]);
        let id = |of: &Value, key: &str| of[key].as_str().unwrap_or_default().to_owned();
        match line["method"].as_str().unwrap_or_default() {
            "item/agentMessage/delta" => {
                if self.item != id(what, "itemId") {
                    self.item = id(what, "itemId");
                    self.said.clear();
                }
                self.said.push_str(what["delta"].as_str().unwrap_or_default());
                self.hub.say(self.said.trim());
            }
            "item/started" if item["type"] == "fileChange" => {
                let (mut paths, mut shows) = (vec![], String::new());
                for change in item["changes"].as_array().into_iter().flatten() {
                    paths.push(id(change, "path"));
                    if let Some(to) = change["kind"]["move_path"].as_str() {
                        paths.push(to.to_owned());
                    }
                    shows += change["diff"].as_str().unwrap_or_default();
                }
                self.paths.insert(id(item, "id"), (paths, shows));
            }
            "item/completed" => match item["type"].as_str() {
                Some("agentMessage") => {
                    self.item = id(item, "id");
                    self.said = id(item, "text");
                    self.hub.say(self.said.trim());
                }
                Some("webSearch") if item["query"].as_str().is_some_and(|q| !q.is_empty()) => {
                    self.hub.looked(&tools::one_line(&format!("Searched the web for {}", id(item, "query")), 90));
                }
                Some("fileChange") => self.edits.ended(&id(item, "id"), item["status"] == "completed"),
                _ => {}
            },
            "item/fileChange/requestApproval" => {
                let change = id(what, "itemId");
                let (paths, shows) = self.paths.remove(&change).unwrap_or_default();
                let allowed = self.edits.allow(&change, &paths, &shows).is_ok();
                wire.answer(line, json!({"decision": if allowed { "accept" } else { "decline" }}))?;
            }
            "mcpServer/elicitation/request" => {
                // Jill's tools ask the user themselves.
                let ours = what["serverName"] == "jill" && what["_meta"]["codex_approval_kind"] == "mcp_tool_call";
                wire.answer(line, json!({"action": if ours { "accept" } else { "decline" }, "content": {}}))?;
            }
            "item/commandExecution/requestApproval" => wire.answer(line, json!({"decision": "decline"}))?,
            "turn/completed" => {
                let error = &what["turn"]["error"];
                self.over = Some(match error["message"].as_str() {
                    Some(why) => Err(tools::one_line(why, 300)),
                    None => Ok(()),
                });
            }
            _ if line.get("id").is_some() && line.get("method").is_some() => wire.no_such_call(line)?,
            _ => {}
        }
        Ok(())
    }
}

impl Mind for Codex {
    fn turn(&mut self, message: &str, hub: &Hub) -> Result<String> {
        self.wire.turn_mark();
        let result = self.work(message, hub);
        self.wire.turn_mark();
        *self.turn.lock().unwrap_or_else(|b| b.into_inner()) = None;
        result
    }

    fn interrupt(&self) -> Box<dyn Fn() + Send> {
        let (thread, turn) = (self.thread.clone(), self.turn.clone());
        self.wire
            .stopper(move || turn.lock().unwrap_or_else(|b| b.into_inner()).as_ref().map(|turn| stop(&thread, turn)))
    }

    fn models(&self) -> &[Model] {
        &self.models
    }

    fn model(&self) -> String {
        self.model.clone()
    }
}
