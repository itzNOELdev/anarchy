//! Claude Code as Jill's thinking, over its streaming JSON. It is started with
//! its reading and file tools and Jill's, and every use of its own is answered
//! here, so it has no way to act that does not pass the hub.

use crate::hub::Hub;
use crate::minds::{Mind, Model, Start, strings};
use crate::own::{Edits, ONLY_JILL};
use crate::wire::{START, Wire};
use crate::{rules, tools};
use anyhow::{Result, bail};
use serde_json::{Value, json};
use std::path::Path;
use std::process::Command;

/// Its tools that read, and the ones that change files, which are refused
/// unless the user opened them. Anything else it is not even told about.
const OWN: &str = "Read,Grep,Glob,WebSearch,WebFetch,Write,Edit,NotebookEdit";

pub struct Claude {
    wire: Wire,
    models: Vec<Model>,
    model: String,
}

impl Claude {
    pub fn start(start: &Start) -> Result<Self> {
        let config = start.write("tools.json", &json!({"mcpServers": {"jill": start.tools}}).to_string())?;
        let mut command = Command::new("claude");
        command
            .args([
                "-p",
                "--input-format",
                "stream-json",
                "--output-format",
                "stream-json",
                "--verbose",
                "--include-partial-messages",
            ])
            .args([
                "--permission-prompt-tool",
                "stdio",
                "--permission-mode",
                "manual",
                "--setting-sources",
                "",
                "--strict-mcp-config",
            ])
            .arg("--mcp-config")
            .arg(&config)
            .args(["--tools", OWN, "--allowedTools", "mcp__jill", "--no-session-persistence"])
            .args(["--system-prompt", include_str!("jill.md")])
            // The user may take minutes to answer a question.
            .env("MCP_TOOL_TIMEOUT", "3600000");
        if let Some(model) = &start.model {
            command.args(["--model", model]);
        }
        if let Some(effort) = &start.effort {
            command.args(["--effort", effort]);
        }
        let wire = Wire::start("Claude Code", command, &start.folder)?;
        wire.send(&json!({"type": "control_request", "request_id": "start", "request": {"subtype": "initialize"}}))?;
        let offers = loop {
            let mut line = wire.next(START)?;
            if line["type"] == "control_response" && line["response"]["request_id"] == "start" {
                break line["response"]["response"]["models"].take();
            }
        };
        let (mut models, mut model) = (vec![], String::new());
        for offer in offers.as_array().into_iter().flatten() {
            let text = |key: &str| offer[key].as_str().unwrap_or_default().to_owned();
            let (id, real) = (text("value"), text("resolvedModel"));
            if start.model.as_ref().map_or(id == "default", |m| *m == id) {
                model = named(&real);
            }
            // The default is one of the others, under another name.
            if id != "default" {
                models.push(Model {
                    id,
                    name: text("displayName"),
                    efforts: strings(&offer["supportedEffortLevels"], ""),
                });
            }
        }
        Ok(Self { wire, models, model })
    }

    fn work(&self, message: &str, hub: &Hub) -> Result<String> {
        self.wire.send(&json!({"type": "user", "message": {"role": "user", "content": message}}))?;
        let mut said = String::new();
        let mut edits = Edits::new(hub);
        loop {
            let line = self.wire.next(None)?;
            match line["type"].as_str() {
                Some("system") if line["subtype"] == "init" => {
                    if let Some(model) = line["model"].as_str() {
                        hub.thinks_with(&named(model), true);
                    }
                }
                Some("control_request") => self.allow(&line, hub, &mut edits)?,
                Some("stream_event") => {
                    let event = &line["event"];
                    match event["type"].as_str() {
                        Some("message_start") => said.clear(),
                        Some("content_block_delta") if event["delta"]["type"] == "text_delta" => {
                            said.push_str(event["delta"]["text"].as_str().unwrap_or_default());
                            hub.say(said.trim());
                        }
                        _ => {}
                    }
                }
                Some("assistant") => {
                    for block in blocks(&line, "tool_use") {
                        if let Some(why) = looked(block["name"].as_str().unwrap_or_default(), &block["input"]) {
                            hub.looked(&why);
                        }
                    }
                }
                Some("user") => {
                    for block in blocks(&line, "tool_result") {
                        edits.ended(block["tool_use_id"].as_str().unwrap_or_default(), block["is_error"] != true);
                    }
                }
                Some("result") => {
                    let text = line["result"].as_str().unwrap_or_default().trim();
                    if line["is_error"] == true && !hub.stopped() {
                        bail!("{}", if text.is_empty() { "Claude Code couldn't finish" } else { text });
                    }
                    return Ok(if text.is_empty() { said.trim().to_owned() } else { text.to_owned() });
                }
                _ => {}
            }
        }
    }

    /// Answers Claude's own permission questions: reading, away from private
    /// places, and changing files while the user has that open.
    fn allow(&self, line: &Value, hub: &Hub, edits: &mut Edits) -> Result<()> {
        let request = &line["request"];
        if request["subtype"] != "can_use_tool" {
            return Ok(());
        }
        let (name, input) = (request["tool_name"].as_str().unwrap_or_default(), &request["input"]);
        let allowed = if ["Write", "Edit", "NotebookEdit"].contains(&name) {
            let text = |key: &str| input[key].as_str().unwrap_or_default();
            let paths: Vec<String> = ["file_path", "notebook_path"]
                .iter()
                .map(|k| text(k))
                .filter(|p| !p.is_empty())
                .map(Into::into)
                .collect();
            let shows = [("old_string", '-'), ("new_string", '+'), ("content", '+'), ("new_source", '+')]
                .iter()
                .flat_map(|(key, sign)| text(key).lines().map(move |l| format!("{sign} {l}\n")))
                .collect::<String>();
            edits.allow(request["tool_use_id"].as_str().unwrap_or_default(), &paths, &shows)
        } else {
            readable(name, input, &hub.home).map_err(Into::into)
        };
        let response = match allowed {
            Ok(()) => json!({"behavior": "allow", "updatedInput": input}),
            Err(why) => json!({"behavior": "deny", "message": why}),
        };
        self.wire.send(
            &json!({"type": "control_response", "response": {"subtype": "success", "request_id": line["request_id"], "response": response}}),
        )
    }
}

impl Mind for Claude {
    fn turn(&mut self, message: &str, hub: &Hub) -> Result<String> {
        self.wire.turn_mark();
        let result = self.work(message, hub);
        self.wire.turn_mark();
        result
    }

    fn interrupt(&self) -> Box<dyn Fn() + Send> {
        self.wire.stopper(|| {
            Some(json!({"type": "control_request", "request_id": "stop", "request": {"subtype": "interrupt"}}))
        })
    }

    fn models(&self) -> &[Model] {
        &self.models
    }

    fn model(&self) -> String {
        self.model.clone()
    }
}

fn blocks<'a>(line: &'a Value, kind: &'static str) -> impl Iterator<Item = &'a Value> {
    line["message"]["content"].as_array().into_iter().flatten().filter(move |b| b["type"] == kind)
}

fn readable(name: &str, input: &Value, home: &Path) -> Result<(), &'static str> {
    // A path that cannot be followed is not readable either.
    let path = |key: &str| rules::real_path(input[key].as_str()?, home);
    match name {
        "WebSearch" | "WebFetch" => Ok(()),
        "Read" if path("file_path").is_some_and(|p| rules::may_read(&p, false, home)) => Ok(()),
        "Grep" | "Glob" => {
            if path("path").is_some_and(|p| rules::may_read(&p, name == "Grep", home)) {
                Ok(())
            } else {
                Err(
                    "Name one folder to search, further in than this. Folders with keys and passwords are never searched.",
                )
            }
        }
        "Read" => Err("That holds private data, and Jill never reads it."),
        _ => Err(ONLY_JILL),
    }
}

/// "claude-opus-5-6" as people write it: "Claude Opus 5.6".
fn named(model: &str) -> String {
    let model = model.split(['[', '@']).next().unwrap_or(model);
    let (mut words, mut numbers) = (vec![], vec![]);
    for part in model.split('-') {
        if part.is_empty() {
            continue;
        }
        if part.chars().all(|c| c.is_ascii_digit()) {
            // Longer ones are the date the model came out.
            if part.len() < 5 {
                numbers.push(part);
            }
        } else {
            words.push(
                part.chars().take(1).flat_map(char::to_uppercase).chain(part.chars().skip(1)).collect::<String>(),
            );
        }
    }
    [words.join(" "), numbers.join(".")].join(" ").trim().to_owned()
}

/// What the card says about one of Claude's own reading steps.
fn looked(name: &str, input: &Value) -> Option<String> {
    let text = |key: &str| input[key].as_str().unwrap_or_default();
    let last = |path: &str| path.trim_end_matches('/').rsplit('/').next().unwrap_or_default().to_owned();
    let step = match name {
        "Read" => format!("Read {}", last(text("file_path"))),
        "Grep" => format!("Searched {}", last(text("path"))),
        "Glob" => format!("Looked for {}", text("pattern")),
        "WebSearch" => format!("Searched the web for {}", text("query")),
        "WebFetch" => format!("Read {}", text("url").split('/').nth(2).unwrap_or("a page")),
        _ => return None,
    };
    Some(tools::one_line(&step, 90))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn models_are_named_as_people_write_them() {
        assert_eq!(named("claude-opus-5-6[1m]"), "Claude Opus 5.6");
        assert_eq!(named("claude-haiku-5-5-20260901"), "Claude Haiku 5.5");
        assert_eq!(named("opusplan"), "Opusplan");
    }

    #[test]
    fn claude_only_reads_and_not_everywhere() {
        let home = Path::new("/home/nobody");
        let ok = |name: &str, input: Value| readable(name, &input, home).is_ok();
        assert!(ok("Read", json!({"file_path": "/usr/share/x"})));
        assert!(ok("Grep", json!({"path": "/usr/share", "pattern": "x"})));
        for (name, input) in [
            ("Read", json!({"file_path": "~/.ssh/id_rsa"})),
            ("Read", json!({"file_path": "/usr/../home/nobody/.ssh/id_rsa"})),
            ("Read", json!({"file_path": "notes.txt"})),
            ("Grep", json!({"pattern": "x"})),
            ("Grep", json!({"path": "~", "pattern": "x"})),
            ("Bash", json!({"command": "ls"})),
            ("Write", json!({"file_path": "/tmp/x"})),
        ] {
            assert!(!ok(name, input.clone()), "{name} {input}");
        }
    }
}
