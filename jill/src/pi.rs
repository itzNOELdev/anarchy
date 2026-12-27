//! Pi as Jill's thinking. It never asks before it uses a tool, so it is started
//! with none but Jill's.

use crate::hub::Hub;
use crate::minds::{Mind, Model, Start};
use crate::tools;
use crate::wire::{START, Wire};
use anyhow::{Result, bail};
use serde_json::{Value, json};
use std::process::Command;

const LEVELS: [&str; 5] = ["off", "low", "medium", "high", "xhigh"];

pub struct Pi {
    wire: Wire,
    models: Vec<Model>,
    model: String,
    pictures: bool,
}

impl Pi {
    pub fn start(start: &Start) -> Result<Self> {
        let mut server = start.tools.clone();
        // The user may take minutes to answer a question.
        server["timeout"] = 3600.into();
        server["exposure"] = "direct".into();
        start.write(".pi/mcp.json", &json!({"mcpServers": {"jill": server}}).to_string())?;
        let mut command = Command::new("pi");
        command
            .args(["--mode", "rpc", "--no-session", "--approve", "--tools", "mcp__jill__*"])
            // What the user added to Pi could act without passing Jill.
            .args(["--no-extensions", "--no-skills", "--no-prompt-templates", "--no-context-files"])
            .args(["--system-prompt", include_str!("jill.md")]);
        if let Some(model) = &start.model {
            command.args(["--model", model]);
        }
        if let Some(effort) = &start.effort {
            command.args(["--thinking", effort]);
        }
        let wire = Wire::start(start.agent.name, command, &start.folder)?;
        let ask = |what: &str| -> Result<Value> {
            wire.send(&json!({"id": what, "type": what}))?;
            loop {
                let mut line = wire.next(START)?;
                if line["type"] == "response" && line["id"] == what {
                    return Ok(line["data"].take());
                }
            }
        };
        let models: Vec<Model> = ask("get_available_models")?["models"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|m| {
                let id = m["id"].as_str()?;
                Some(Model {
                    id: format!("{}/{id}", m["provider"].as_str()?),
                    name: m["name"].as_str().unwrap_or(id).into(),
                    efforts: if m["reasoning"] == true { LEVELS.map(Into::into).into() } else { vec![] },
                })
            })
            .collect();
        if models.is_empty() {
            bail!("Pi isn't signed in to anything yet. Open Pi and use /login first");
        }
        let using = ask("get_state")?;
        let using = &using["model"];
        let pictures = using["input"].as_array().is_some_and(|a| a.iter().any(|v| v == "image"));
        let model = using["name"].as_str().or(using["id"].as_str()).unwrap_or(start.agent.name).to_owned();
        Ok(Self { wire, models, model, pictures })
    }

    fn work(&self, message: &str, hub: &Hub) -> Result<String> {
        hub.thinks_with(&self.model, self.pictures);
        self.wire.send(&json!({"id": "ask", "type": "prompt", "message": message}))?;
        let (mut said, mut trouble) = (String::new(), None);
        loop {
            let line = self.wire.next(None)?;
            match line["type"].as_str() {
                Some("message_update") if line["assistantMessageEvent"]["type"] == "text_delta" => {
                    said.push_str(line["assistantMessageEvent"]["delta"].as_str().unwrap_or_default());
                    hub.say(said.trim());
                }
                // Only the last words are the answer.
                Some("tool_execution_start") => said.clear(),
                Some("message_end") if line["message"]["role"] == "assistant" => {
                    trouble = line["message"]["errorMessage"].as_str().map(|e| tools::one_line(e, 300));
                }
                Some("agent_settled") => {
                    if let Some(why) = trouble.filter(|_| !hub.stopped()) {
                        bail!("{why}");
                    }
                    return Ok(said.trim().to_owned());
                }
                Some("response") if line["id"] == "ask" && line["success"] == false => {
                    bail!("{}", tools::one_line(line["error"].as_str().unwrap_or("Pi couldn't start on that"), 300));
                }
                _ => {}
            }
        }
    }
}

impl Mind for Pi {
    fn turn(&mut self, message: &str, hub: &Hub) -> Result<String> {
        self.wire.turn_mark();
        let result = self.work(message, hub);
        self.wire.turn_mark();
        result
    }

    fn interrupt(&self) -> Box<dyn Fn() + Send> {
        self.wire.stopper(|| Some(json!({"type": "abort"})))
    }

    fn models(&self) -> &[Model] {
        &self.models
    }

    fn model(&self) -> String {
        self.model.clone()
    }
}
