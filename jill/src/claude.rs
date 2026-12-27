//! Claude Code as Jill's thinking, over its streaming JSON. It is started with
//! only its reading tools and Jill's, and every other request it makes is
//! refused here, so it has no way to act that does not pass the hub.

use crate::hub::Hub;
use crate::{rules, tools};
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::fs::File;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, mpsc};
use std::time::Duration;

/// Its tools that only read. Anything else it is not even told about.
const READS: &str = "Read,Grep,Glob,WebSearch,WebFetch";
/// How long a stopped Claude has to end its turn before it is ended.
const GRACE: Duration = Duration::from_secs(4);

pub struct Claude {
    child: Child,
    input: Arc<Mutex<ChildStdin>>,
    lines: mpsc::Receiver<Value>,
    /// Counts turns; odd while one is running.
    turns: Arc<AtomicU64>,
}

fn send(input: &Mutex<ChildStdin>, message: &Value) -> std::io::Result<()> {
    let mut input = input.lock().unwrap_or_else(|b| b.into_inner());
    writeln!(input, "{message}")?;
    input.flush()
}

impl Claude {
    pub fn start(folder: &Path, tools_server: &Value, model: Option<&str>) -> Result<Self> {
        // In a file only the user can read: a command line is open to everyone.
        let config = folder.join("tools.json");
        crate::undo::write_whole(&config, json!({"mcpServers": {"jill": tools_server}}).to_string().as_bytes())?;
        std::fs::set_permissions(&config, std::fs::Permissions::from_mode(0o600))?;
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
            .args(["--tools", READS, "--allowedTools", "mcp__jill", "--no-session-persistence"])
            .args(["--system-prompt", include_str!("jill.md")]);
        if let Some(model) = model {
            command.args(["--model", model]);
        }
        command
            .current_dir(folder)
            // The user may take minutes to answer a question.
            .env("MCP_TOOL_TIMEOUT", "3600000")
            .env_remove("LISTEN_FDS")
            .env_remove("LISTEN_PID")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(File::create(folder.join("claude.log"))?)
            .process_group(0);
        // SAFETY: prctl only sets a flag on the new process, and is safe after fork.
        unsafe {
            command.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let mut child = command.spawn().context("Claude Code didn't start. Is it installed and signed in?")?;
        let input = Arc::new(Mutex::new(child.stdin.take().unwrap()));
        let out = BufReader::new(child.stdout.take().unwrap());
        let (tell, lines) = mpsc::channel();
        std::thread::spawn(move || {
            for line in out.lines().map_while(Result::ok) {
                if let Ok(value) = serde_json::from_str(&line)
                    && tell.send(value).is_err()
                {
                    return;
                }
            }
        });
        send(&input, &json!({"type": "control_request", "request_id": "start", "request": {"subtype": "initialize"}}))?;
        Ok(Self { child, input, lines, turns: Arc::default() })
    }

    /// Ends the next turn from another thread.
    pub fn interrupt(&self) -> Box<dyn Fn() + Send> {
        let (input, turns, group) = (self.input.clone(), self.turns.clone(), self.child.id() as i32);
        let this = turns.load(Ordering::SeqCst) + 1;
        Box::new(move || {
            let _ = send(
                &input,
                &json!({"type": "control_request", "request_id": format!("stop-{this}"), "request": {"subtype": "interrupt"}}),
            );
            let turns = turns.clone();
            std::thread::spawn(move || {
                std::thread::sleep(GRACE);
                if turns.load(Ordering::SeqCst) == this {
                    tools::stop_group(group);
                }
            });
        })
    }

    /// Sends one message and works until Claude has answered it.
    pub fn turn(&mut self, message: &str, hub: &Hub) -> Result<String> {
        self.turns.fetch_add(1, Ordering::SeqCst);
        let result = self.work(message, hub);
        self.turns.fetch_add(1, Ordering::SeqCst);
        result
    }

    fn work(&self, message: &str, hub: &Hub) -> Result<String> {
        send(&self.input, &json!({"type": "user", "message": {"role": "user", "content": message}}))
            .context("Claude Code has ended")?;
        let mut said = String::new();
        loop {
            let line = match self.lines.recv() {
                Ok(line) => line,
                Err(_) => {
                    let log = std::fs::read_to_string(hub.root.join("agent/claude.log")).unwrap_or_default();
                    let last = log.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("it gave no reason");
                    bail!("Claude Code stopped: {}", tools::one_line(last, 200));
                }
            };
            match line["type"].as_str() {
                Some("system") if line["subtype"] == "init" => {
                    if let Some(model) = line["model"].as_str() {
                        hub.thinks_with(&named(model));
                    }
                }
                Some("control_request") => self.allow(&line, hub)?,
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
                    for block in
                        line["message"]["content"].as_array().into_iter().flatten().filter(|b| b["type"] == "tool_use")
                    {
                        if let Some(why) = looked(block["name"].as_str().unwrap_or_default(), &block["input"]) {
                            hub.looked(&why);
                        }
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
    /// places, and nothing else.
    fn allow(&self, line: &Value, hub: &Hub) -> Result<()> {
        let request = &line["request"];
        if request["subtype"] != "can_use_tool" {
            return Ok(());
        }
        let (name, input) = (request["tool_name"].as_str().unwrap_or_default(), &request["input"]);
        let refusal = readable(name, input, &hub.home).err();
        let response = match refusal {
            None => json!({"behavior": "allow", "updatedInput": input}),
            Some(why) => json!({"behavior": "deny", "message": why}),
        };
        send(
            &self.input,
            &json!({"type": "control_response", "response": {"subtype": "success", "request_id": line["request_id"], "response": response}}),
        )?;
        Ok(())
    }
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
        _ => Err("Only the tools from \"jill\" can do that."),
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

impl Drop for Claude {
    fn drop(&mut self) {
        tools::stop_group(self.child.id() as i32);
        let _ = self.child.wait();
    }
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
