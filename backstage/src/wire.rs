//! The socket the desktop and the command talk to the helper through: a line of JSON each way.

use crate::held::folder;
use crate::watch::Event;
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::sync::mpsc::{Sender, channel};
use std::time::Duration;
use std::{fs, thread};

pub fn serve(tell: Sender<Event>) -> Result<()> {
    let path = folder()?.join("socket");
    let _ = fs::remove_file(&path);
    let listener = UnixListener::bind(&path).with_context(|| path.display().to_string())?;
    thread::spawn(move || {
        for (from, stream) in (1..).zip(listener.incoming()) {
            let Ok(stream) = stream else { continue };
            let tell = tell.clone();
            thread::spawn(move || {
                let _ = hear(from, stream, &tell);
                let _ = tell.send(Event::Gone(from));
            });
        }
    });
    Ok(())
}

fn hear(from: u64, stream: UnixStream, tell: &Sender<Event>) -> Result<()> {
    let mut out = stream.try_clone()?;
    out.set_write_timeout(Some(Duration::from_secs(5)))?;
    let (answer, answers) = channel::<String>();
    thread::spawn(move || {
        for line in answers {
            if out.write_all(line.as_bytes()).and_then(|()| out.write_all(b"\n")).is_err() {
                let _ = out.shutdown(std::net::Shutdown::Both);
                break;
            }
        }
    });
    let mut lines = BufReader::new(stream);
    let mut line = String::new();
    loop {
        line.clear();
        if lines.by_ref().take(64 << 10).read_line(&mut line)? == 0 {
            return Ok(());
        }
        match serde_json::from_str(&line) {
            Ok(what) => tell.send(Event::Asked { from, what, answer: answer.clone() })?,
            Err(_) => answer.send(json!({ "error": "that is not JSON" }).to_string())?,
        }
    }
}

pub struct Line(BufReader<UnixStream>);

impl Line {
    pub fn open() -> Result<Self> {
        let stream = UnixStream::connect(folder()?.join("socket")).context("Backstage is not running")?;
        Ok(Self(BufReader::new(stream)))
    }

    pub fn say(&mut self, what: &Value) -> Result<()> {
        Ok(writeln!(self.0.get_mut(), "{what}")?)
    }

    pub fn next(&mut self) -> Result<Value> {
        let mut line = String::new();
        if self.0.read_line(&mut line)? == 0 {
            bail!("Backstage stopped");
        }
        let answer: Value = serde_json::from_str(&line)?;
        if let Some(problem) = answer["error"].as_str() {
            bail!("{problem}");
        }
        Ok(answer)
    }
}

pub fn ask(words: &[String]) -> Result<Value> {
    let mut line = Line::open()?;
    line.say(&json!({ "do": words }))?;
    line.next()
}
