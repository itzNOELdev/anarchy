//! A model on this computer as Jill's thinking, spoken to through Ollama
//! itself. There is no agent in between: it has Jill's tools and nothing else.

use crate::hub::Hub;
use crate::minds::{Mind, Model, Start};
use crate::tools;
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{Shutdown, TcpStream};
use std::sync::{Arc, Mutex};
use std::time::Duration;

/// Ollama gives a model 4096 tokens unless asked, which Jill's instructions and
/// tools nearly fill.
const ROOM: u32 = 16_384;
/// Steps in one request before it is going round in circles.
const STEPS: usize = 30;
/// How much of a tool's answer a small model is given.
const ANSWER: usize = 6000;

pub struct Ollama {
    models: Vec<Model>,
    model: String,
    think: bool,
    talk: Vec<Value>,
    /// The answer under way, which stopping cuts off.
    line: Line,
}

type Line = Arc<Mutex<Option<TcpStream>>>;

/// Sends one request and returns what follows the answer's head. In HTTP 1.0,
/// so that the answer comes as it is and ends when the connection does. `line`
/// is there from the start, since a model can take long to load.
fn request(method: &str, path: &str, body: &str, line: Option<&Line>) -> Result<BufReader<TcpStream>> {
    let host = "127.0.0.1:11434";
    let stream = TcpStream::connect_timeout(&host.parse()?, Duration::from_secs(5)).context("Ollama isn't running")?;
    if let Some(line) = line {
        *line.lock().unwrap_or_else(|b| b.into_inner()) = Some(stream.try_clone()?);
    }
    write!(
        &stream,
        "{method} {path} HTTP/1.0\r\nHost: {host}\r\nContent-Type: application/json\r\nContent-Length: {}\r\n\r\n{body}",
        body.len()
    )?;
    let mut answer = BufReader::new(stream);
    let mut line = String::new();
    answer.read_line(&mut line)?;
    let ok = line.split_whitespace().nth(1) == Some("200");
    while line.trim_end() != "" {
        line.clear();
        answer.read_line(&mut line)?;
    }
    if !ok {
        let mut why = String::new();
        answer.take(4096).read_to_string(&mut why)?;
        let why =
            serde_json::from_str::<Value>(&why).ok().and_then(|v| v["error"].as_str().map(Into::into)).unwrap_or(why);
        bail!("Ollama: {}", tools::one_line(&why, 300));
    }
    Ok(answer)
}

/// A model that can think first is given the choice. Most take only yes or no.
fn thinks(model: &str) -> Vec<String> {
    let said = request("POST", "/api/show", &json!({"model": model}).to_string(), None);
    let said: Value = said.ok().and_then(|r| serde_json::from_reader(r).ok()).unwrap_or_default();
    let can = said["capabilities"].as_array().is_some_and(|all| all.iter().any(|c| c == "thinking"));
    if can { vec!["off".into(), "on".into()] } else { vec![] }
}

impl Ollama {
    pub fn start(start: &Start) -> Result<Self> {
        let all: Value = serde_json::from_reader(request("GET", "/api/tags", "", None)?)?;
        let models: Vec<Model> = all["models"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|m| m["name"].as_str())
            .map(|name| Model { id: name.into(), name: name.into(), efforts: thinks(name) })
            .collect();
        let first = models.first().context("Ollama has no models yet. Download one first")?.id.clone();
        let model = start.model.clone().filter(|m| models.iter().any(|o| o.id == *m)).unwrap_or(first);
        let think =
            start.effort.as_deref() == Some("on") && models.iter().any(|m| m.id == model && !m.efforts.is_empty());
        let talk = vec![json!({"role": "system", "content": include_str!("jill.md")})];
        Ok(Self { models, model, think, talk, line: Arc::default() })
    }

    /// One answer from the model: its words, as they come, and the tools it calls.
    fn answer(&self, tools: &Value, hub: &Hub) -> Result<Value> {
        let body = json!({
            "model": self.model, "messages": self.talk, "tools": tools, "stream": true, "think": self.think,
            "options": {"num_ctx": ROOM},
        });
        let answer = request("POST", "/api/chat", &body.to_string(), Some(&self.line))?;
        if hub.stopped() {
            bail!("Stopped");
        }
        let (mut said, mut calls) = (String::new(), vec![]);
        for line in answer.lines() {
            let line: Value = serde_json::from_str(&line?)?;
            if let Some(why) = line["error"].as_str() {
                bail!("Ollama: {}", tools::one_line(why, 300));
            }
            said.push_str(line["message"]["content"].as_str().unwrap_or_default());
            hub.say(said.trim());
            calls.extend(line["message"]["tool_calls"].as_array().into_iter().flatten().cloned());
            if line["done"] == true {
                return Ok(json!({"role": "assistant", "content": said.trim(), "tool_calls": calls}));
            }
        }
        bail!("Ollama stopped in the middle of its answer")
    }
}

impl Mind for Ollama {
    fn turn(&mut self, message: &str, hub: &Hub) -> Result<String> {
        hub.thinks_with(&self.model, false);
        let list = tools::list(false, &hub.home, hub.in_job());
        let tools: Value = list
            .as_array()
            .into_iter()
            .flatten()
            .map(|t| {
                json!({"type": "function", "function": {"name": t["name"], "description": t["description"], "parameters": t["inputSchema"]}})
            })
            .collect();
        self.talk.push(json!({"role": "user", "content": message}));
        for _ in 0..STEPS {
            let answer = self.answer(&tools, hub)?;
            let calls = answer["tool_calls"].as_array().cloned().unwrap_or_default();
            let said = answer["content"].as_str().unwrap_or_default().to_owned();
            self.talk.push(answer);
            if calls.is_empty() {
                if said.is_empty() {
                    bail!("{} had nothing to say. A larger model may do better", self.model);
                }
                return Ok(said);
            }
            for call in calls {
                let (name, args) =
                    (call["function"]["name"].as_str().unwrap_or_default(), &call["function"]["arguments"]);
                let result =
                    tools::call(hub, name, args).map(|(text, _)| text).unwrap_or_else(|e| format!("Failed: {e:#}"));
                let result: String = result.chars().take(ANSWER).collect();
                self.talk.push(json!({"role": "tool", "tool_name": name, "content": result}));
            }
            if hub.stopped() {
                bail!("Stopped");
            }
        }
        bail!("It took {STEPS} steps without an answer, so I stopped it")
    }

    fn interrupt(&self) -> Box<dyn Fn() + Send> {
        let line = self.line.clone();
        Box::new(move || {
            if let Some(line) = &*line.lock().unwrap_or_else(|b| b.into_inner()) {
                let _ = line.shutdown(Shutdown::Both);
            }
        })
    }

    fn models(&self) -> &[Model] {
        &self.models
    }

    fn model(&self) -> String {
        self.model.clone()
    }
}
