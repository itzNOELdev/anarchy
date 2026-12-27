//! An agent's program at the other end of a pipe, with one JSON message to a
//! line, which is how every one of them talks.

use crate::tools;
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::fs::File;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, mpsc};
use std::time::Duration;

/// How long a stopped agent has to end its turn before it is ended.
const GRACE: Duration = Duration::from_secs(4);
/// How long an agent may take to answer while it starts.
pub const START: Option<Duration> = Some(Duration::from_secs(40));

type Input = Arc<Mutex<ChildStdin>>;

pub struct Wire {
    name: &'static str,
    child: Child,
    input: Input,
    lines: mpsc::Receiver<Value>,
    log: PathBuf,
    /// Counts turns; odd while one is running.
    turns: Arc<AtomicU64>,
    calls: u64,
}

fn send(input: &Input, message: &Value) -> std::io::Result<()> {
    let mut input = input.lock().unwrap_or_else(|b| b.into_inner());
    writeln!(input, "{message}")?;
    input.flush()
}

impl Wire {
    pub fn start(name: &'static str, mut command: Command, folder: &Path) -> Result<Self> {
        let log = folder.join("log");
        command
            .current_dir(folder)
            .env_remove("LISTEN_FDS")
            .env_remove("LISTEN_PID")
            .env_remove("NOTIFY_SOCKET")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(File::create(&log)?)
            .process_group(0);
        // SAFETY: prctl only sets a flag on the new process, and is safe after fork.
        unsafe {
            command.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        let mut child = command.spawn().with_context(|| format!("{name} didn't start. Is it installed?"))?;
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
        Ok(Self { name, child, input, lines, log, turns: Arc::default(), calls: 0 })
    }

    pub fn send(&self, message: &Value) -> Result<()> {
        send(&self.input, message).with_context(|| format!("{} has ended", self.name))
    }

    /// The next message, or why there will be none.
    pub fn next(&self, wait: Option<Duration>) -> Result<Value> {
        let got = match wait {
            Some(wait) => self.lines.recv_timeout(wait),
            None => self.lines.recv().map_err(Into::into),
        };
        match got {
            Ok(line) => Ok(line),
            Err(mpsc::RecvTimeoutError::Timeout) => bail!("{} didn't answer", self.name),
            Err(mpsc::RecvTimeoutError::Disconnected) => {
                let log = std::fs::read_to_string(&self.log).unwrap_or_default();
                let last = log.lines().rev().find(|l| !l.trim().is_empty()).unwrap_or("it gave no reason");
                bail!("{} stopped: {}", self.name, tools::one_line(last, 200))
            }
        }
    }

    /// Calls a JSON-RPC method and returns its result. What arrives before the
    /// answer goes to `on`.
    pub fn call(
        &mut self,
        method: &str,
        params: Value,
        wait: Option<Duration>,
        mut on: impl FnMut(&Self, &Value) -> Result<()>,
    ) -> Result<Value> {
        self.calls += 1;
        let id = self.calls;
        self.send(&json!({"jsonrpc": "2.0", "id": id, "method": method, "params": params}))?;
        loop {
            let mut line = self.next(wait)?;
            if line["id"] == id && line.get("method").is_none() {
                if let Some(error) = line.get("error").filter(|e| !e.is_null()) {
                    let said = error["message"].as_str().unwrap_or("it gave no reason");
                    bail!("{}: {}", self.name, tools::one_line(said, 300));
                }
                return Ok(line["result"].take());
            }
            on(self, &line)?;
        }
    }

    /// Answers a call the agent made.
    pub fn answer(&self, call: &Value, result: Value) -> Result<()> {
        self.send(&json!({"jsonrpc": "2.0", "id": call["id"], "result": result}))
    }

    pub fn no_such_call(&self, call: &Value) -> Result<()> {
        self.send(
            &json!({"jsonrpc": "2.0", "id": call["id"], "error": {"code": -32601, "message": "Not available here"}}),
        )
    }

    /// Marks where a turn starts and where it ends.
    pub fn turn_mark(&self) {
        self.turns.fetch_add(1, Ordering::SeqCst);
    }

    /// Ends the next turn from another thread: asks with the message given,
    /// and ends the program when that does not help.
    pub fn stopper(&self, message: impl Fn() -> Option<Value> + Send + 'static) -> Box<dyn Fn() + Send> {
        let (input, turns, group) = (self.input.clone(), self.turns.clone(), self.child.id() as i32);
        let this = turns.load(Ordering::SeqCst) + 1;
        Box::new(move || {
            if let Some(message) = message() {
                let _ = send(&input, &message);
            }
            let turns = turns.clone();
            std::thread::spawn(move || {
                std::thread::sleep(GRACE);
                if turns.load(Ordering::SeqCst) == this {
                    tools::stop_group(group);
                }
            });
        })
    }
}

impl Drop for Wire {
    fn drop(&mut self) {
        tools::stop_group(self.child.id() as i32);
        let _ = self.child.wait();
    }
}
