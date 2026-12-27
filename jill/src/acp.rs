//! OpenCode and Antigravity as Jill's thinking, over the Agent Client Protocol.
//! Both ask here before they use a tool of their own, and are told no unless it
//! reads something Jill may read, or the user opened their file tools.

use crate::hub::Hub;
use crate::minds::{Mind, Model, Start, short, strings};
use crate::own::{Edits, ONLY_JILL};
use crate::wire::{START, Wire};
use crate::{rules, tools};
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::path::Path;
use std::process::Command;

pub struct Acp {
    wire: Wire,
    session: String,
    models: Vec<Model>,
    model: String,
    pictures: bool,
}

const ANTIGRAVITY: &str = "\n\nHow to call your tools here:\n- Jill's tools are on the MCP server \"jill\": use call_mcp_tool with ServerName \"jill\". Your own run_command, write_file, edit_file, schedule and subagent tools are shut; do not try them.\n";

impl Acp {
    pub fn start(start: &Start) -> Result<Self> {
        let mut command;
        if start.agent.id == "agy" {
            always_allowed(start.home)?;
            command = boxed(start)?;
            start.write("AGENTS.md", &format!("{}{ANTIGRAVITY}", include_str!("jill.md")))?;
            // Its shared server would outlive her.
            command.args(["agy", "--no-server", "acp"]);
        } else {
            let mut rules = vec![json!({"action": "*", "resource": "*", "effect": "deny"})];
            for (actions, effect) in
                [(["jill_*", "websearch", "webfetch"], "allow"), (["edit", "external_directory", "shell"], "ask")]
            {
                rules.extend(actions.map(|a| json!({"action": a, "resource": "*", "effect": effect})));
            }
            let config = json!({
                "$schema": "https://opencode.ai/config.json",
                "default_agent": "jill",
                "agents": {"jill": {"mode": "primary", "system": include_str!("jill.md"), "permissions": rules}},
                "permissions": rules,
                // The user may take minutes to answer a question.
                "mcp": {"timeout": {"execution": 3_600_000}},
            });
            start.write("opencode.json", &config.to_string())?;
            command = Command::new("opencode");
            command.arg("acp");
        }
        let mut wire = Wire::start(start.agent.name, command, &start.folder)?;
        let quiet = |wire: &Wire, line: &Value| {
            if line.get("id").is_some() { wire.no_such_call(line) } else { Ok(()) }
        };
        let able = json!({"protocolVersion": 1, "clientCapabilities": {"fs": {"readTextFile": false, "writeTextFile": false}, "terminal": false}});
        let agent = wire.call("initialize", able, START, quiet)?;
        let pictures = agent["agentCapabilities"]["promptCapabilities"]["image"] == true;
        let env: Vec<Value> = start.tools["env"]
            .as_object()
            .into_iter()
            .flatten()
            .map(|(name, value)| json!({"name": name, "value": value}))
            .collect();
        let server =
            json!({"name": "jill", "command": start.tools["command"], "args": start.tools["args"], "env": env});
        let session = wire.call("session/new", json!({"cwd": start.folder, "mcpServers": [server]}), START, quiet)?;
        let id = session["sessionId"].as_str().context("it did not start a conversation")?.to_owned();

        let mut options = session["configOptions"].as_array().cloned().unwrap_or_default();
        let option = |name: &str| options.iter().find(|o| o["id"] == name);
        if option("mode").is_some_and(|m| m["currentValue"] != "default") && start.agent.id == "agy" {
            // A mode the user prefers may approve things by itself.
            wire.call(
                "session/set_config_option",
                json!({"sessionId": id, "configId": "mode", "value": "default"}),
                START,
                quiet,
            )?;
        }
        let offer = option("model").cloned().unwrap_or_default();
        let mut models: Vec<Model> = offer["options"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|m| {
                Some(Model { id: m["value"].as_str()?.into(), name: m["name"].as_str()?.into(), efforts: vec![] })
            })
            .collect();
        let mut using = offer["currentValue"].as_str().unwrap_or_default().to_owned();
        if let Some(model) = &start.model
            && *model != using
        {
            let set = json!({"sessionId": id, "configId": "model", "value": model});
            let mut now = wire.call("session/set_config_option", set, START, quiet)?;
            if let Value::Array(now) = now["configOptions"].take() {
                options = now;
            }
            using = model.clone();
        }
        // The levels are those of the model in use, which is the last thing said.
        let effort = options.iter().find(|o| o["category"] == "thought_level").cloned().unwrap_or_default();
        let efforts = strings(&effort["options"], "value");
        // An assistant on a desktop is worth more quick than thorough.
        let level = start.effort.clone().or_else(|| (start.agent.id == "agy").then(|| "low".into()));
        if let Some(level) = level.filter(|l| efforts.contains(l)) {
            wire.call(
                "session/set_config_option",
                json!({"sessionId": id, "configId": effort["id"], "value": level}),
                START,
                quiet,
            )?;
        }
        for model in &mut models {
            // Its own "default" is what no choice means already.
            model.efforts = efforts.iter().filter(|e| *e != "default").cloned().collect();
        }
        let model = models.iter().find(|m| m.id == using).map_or(using, |m| short(&m.name).to_owned());
        Ok(Self { wire, session: id, models, model, pictures })
    }

    fn work(&mut self, message: &str, hub: &Hub) -> Result<String> {
        hub.thinks_with(&self.model, self.pictures);
        let mut turn = Turn { hub, said: String::new(), acted: false, edits: Edits::new(hub) };
        let ended = self.wire.call(
            "session/prompt",
            json!({"sessionId": self.session, "prompt": [{"type": "text", "text": message}]}),
            None,
            |wire, line| turn.hear(wire, line),
        )?;
        let said = turn.said.trim().to_owned();
        if said.is_empty() && !hub.stopped() {
            match ended["stopReason"].as_str() {
                Some("refusal") => bail!("The model would not answer that"),
                Some("max_tokens" | "max_turn_requests") => bail!("It ran out of room before it had an answer"),
                _ => {}
            }
        }
        Ok(said)
    }
}

/// Antigravity reads and writes in /tmp without asking anyone. So it sees every
/// disk as read-only but for its own folders, and a /tmp of its own. Jill's
/// tools do their work in the helper, outside of this.
fn boxed(start: &Start) -> Result<Command> {
    let mut command = Command::new("bwrap");
    command.args(["--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp", "--tmpfs", "/var/tmp"]);
    let its_own = start.home.join(".gemini");
    std::fs::create_dir_all(&its_own)?;
    for folder in [its_own.canonicalize()?, start.folder.canonicalize()?] {
        command.arg("--bind").arg(&folder).arg(&folder);
    }
    command.args(["--die-with-parent", "--chdir"]).arg(&start.folder).arg("--");
    Ok(command)
}

/// Antigravity's saved rules can answer its questions before they reach Jill.
fn always_allowed(home: &Path) -> Result<()> {
    let path = home.join(".gemini/antigravity-cli/settings.json");
    let Ok(text) = std::fs::read(&path) else { return Ok(()) };
    let settings: Value = serde_json::from_slice(&text).context("Antigravity's settings can't be read")?;
    if settings["permissions"]["allow"].as_array().is_some_and(|a| !a.is_empty()) {
        bail!(
            "Antigravity has \"always allow\" rules saved, which would let it act without asking Jill. Remove them with /permissions in agy, or choose another agent"
        );
    }
    Ok(())
}

struct Turn<'a> {
    hub: &'a Hub,
    said: String,
    /// Whether it did something since it last spoke: only the last words are the answer.
    acted: bool,
    edits: Edits<'a>,
}

impl Turn<'_> {
    fn hear(&mut self, wire: &Wire, line: &Value) -> Result<()> {
        match line["method"].as_str().unwrap_or_default() {
            "session/request_permission" => {
                let call = &line["params"]["toolCall"];
                let allowed = self.allow(call).is_ok();
                let kind = if allowed { "allow_once" } else { "reject_once" };
                let option = line["params"]["options"].as_array().into_iter().flatten().find(|o| o["kind"] == kind);
                let outcome = match option {
                    Some(option) => json!({"outcome": "selected", "optionId": option["optionId"]}),
                    None => json!({"outcome": "cancelled"}),
                };
                wire.answer(line, json!({"outcome": outcome}))?;
            }
            "session/update" => {
                let update = &line["params"]["update"];
                match update["sessionUpdate"].as_str() {
                    Some("agent_message_chunk") => {
                        if std::mem::take(&mut self.acted) {
                            self.said.clear();
                        }
                        self.said.push_str(update["content"]["text"].as_str().unwrap_or_default());
                        self.hub.say(self.said.trim());
                    }
                    Some("tool_call") => {
                        self.acted = true;
                        if let Some(why) = looked(update) {
                            self.hub.looked(&why);
                        }
                    }
                    Some("tool_call_update") if update["status"] == "completed" || update["status"] == "failed" => {
                        self.edits
                            .ended(update["toolCallId"].as_str().unwrap_or_default(), update["status"] == "completed");
                    }
                    _ => {}
                }
            }
            _ if line.get("id").is_some() && line.get("method").is_some() => wire.no_such_call(line)?,
            _ => {}
        }
        Ok(())
    }

    fn allow(&mut self, call: &Value) -> Result<(), String> {
        let (name, input) = (call["name"].as_str().unwrap_or_default(), &call["rawInput"]);
        if ours(name, input) {
            return Ok(());
        }
        let paths = paths(call);
        match call["kind"].as_str() {
            Some("read") if !paths.is_empty() => {
                let may = |p: &String| {
                    rules::real_path(p, &self.hub.home).is_some_and(|p| rules::may_read(&p, false, &self.hub.home))
                };
                if paths.iter().all(may) { Ok(()) } else { Err(ONLY_JILL.into()) }
            }
            Some("edit") => self.edits.allow(call["toolCallId"].as_str().unwrap_or_default(), &paths, &change(call)),
            _ => Err(ONLY_JILL.into()),
        }
    }
}

/// Whether a call is to one of Jill's own tools, which ask the user themselves.
fn ours(name: &str, input: &Value) -> bool {
    name.starts_with("jill_") || name == "call_mcp_tool" && input["ServerName"] == "jill"
}

fn paths(call: &Value) -> Vec<String> {
    let mut all: Vec<String> = call["locations"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|l| l["path"].as_str())
        .chain(["Path", "filePath", "path"].iter().filter_map(|k| call["rawInput"][k].as_str()))
        .map(Into::into)
        .collect();
    all.sort();
    all.dedup();
    all
}

/// What a change would write, as far as the agent says.
fn change(call: &Value) -> String {
    let mut shows = String::new();
    for part in call["content"].as_array().into_iter().flatten().filter(|c| c["type"] == "diff") {
        for (key, sign) in [("oldText", '-'), ("newText", '+')] {
            for line in part[key].as_str().unwrap_or_default().lines() {
                shows += &format!("{sign} {line}\n");
            }
        }
    }
    if shows.is_empty() {
        let input = &call["rawInput"];
        shows = ["Content", "content", "patchText", "patch"]
            .iter()
            .find_map(|k| input[k].as_str())
            .unwrap_or_default()
            .into();
    }
    shows
}

/// What the card says about one of the agent's own reading steps.
fn looked(call: &Value) -> Option<String> {
    let input = &call["rawInput"];
    let step = if let Some(query) = input["query"].as_str() {
        format!("Searched the web for {query}")
    } else if call["kind"] == "read" {
        let path = paths(call).into_iter().next()?;
        if path.contains("/mcp/jill/") {
            // How it looks up what Jill's tools take.
            return None;
        }
        format!("Read {}", path.trim_end_matches('/').rsplit('/').next()?)
    } else {
        return None;
    };
    Some(tools::one_line(&step, 90))
}

impl Mind for Acp {
    fn turn(&mut self, message: &str, hub: &Hub) -> Result<String> {
        self.wire.turn_mark();
        let result = self.work(message, hub);
        self.wire.turn_mark();
        result
    }

    fn interrupt(&self) -> Box<dyn Fn() + Send> {
        let session = self.session.clone();
        self.wire.stopper(move || {
            Some(json!({"jsonrpc": "2.0", "method": "session/cancel", "params": {"sessionId": session}}))
        })
    }

    fn models(&self) -> &[Model] {
        &self.models
    }

    fn model(&self) -> String {
        self.model.clone()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_jills_server_passes_as_hers() {
        assert!(ours("jill_run_command", &Value::Null));
        assert!(ours("call_mcp_tool", &json!({"ServerName": "jill", "ToolName": "open"})));
        assert!(!ours("call_mcp_tool", &json!({"ServerName": "mail", "ToolName": "jill_send"})));
        assert!(!ours("run_command", &json!({"ServerName": "jill"})));
        assert!(!ours("shell", &json!({"command": "jill_"})));
    }
}
