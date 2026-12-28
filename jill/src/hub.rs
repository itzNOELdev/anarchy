//! The middle of the helper: what the card shows, who is connected, and the
//! questions only the user can answer.

use crate::jobs::{self, Job};
use crate::minds::AskMode;
use crate::rules::Level;
use crate::store::{Fact, History, Memory, MemoryEntry};
use crate::tools;
use crate::undo::{self, Undo};
use crate::voice::Voice;
use anyhow::{Context, Result, anyhow, bail};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::io::Write;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::{Condvar, Mutex, MutexGuard, OnceLock, mpsc};
use std::time::{Duration, Instant};

/// Silence is a no.
const PATIENCE: Duration = Duration::from_secs(600);
/// How long the helper stays with nothing to do and nobody connected.
const IDLE: Duration = Duration::from_secs(300);
/// A request running longer than this with the card closed sends a notification.
const LONG_JOB: Duration = Duration::from_secs(20);
const TIMEOUT: Duration = Duration::from_secs(5);

/// A tool's question to the user, and what the card says about the step.
pub struct Ask<'a> {
    pub level: Level,
    pub title: &'a str,
    pub why: &'a str,
    pub what: &'a str,
    pub note: &'a str,
}

#[derive(Clone, Copy, PartialEq, Debug)]
enum Answer {
    Task,
    Once,
    No,
}

struct Client {
    out: UnixStream,
    /// The desktop's own card, the only one that can answer.
    card: bool,
    /// It is on the screen now.
    open: bool,
}

struct JobRun {
    id: String,
    title: String,
    once: bool,
    waiting: Option<String>,
    /// Stopped only to make way for the user, so it starts over afterwards.
    again: bool,
}

struct Task {
    id: i64,
    chat: i64,
    request: String,
    /// The user said yes to changes for the rest of this task.
    allowed: bool,
    stopped: bool,
    /// Where Jill left the pointer. Moving it takes the task back.
    pointer: Option<(i64, i64)>,
    used_hands: bool,
    refused: usize,
    /// Whether this agent can take a picture in a tool result.
    pictures: bool,
    /// The user opened the agent's own file tool, for this request only.
    own_open: bool,
    undo: Undo,
    started: Instant,
    notified: bool,
    job: Option<JobRun>,
}

#[derive(Default)]
struct State {
    clients: HashMap<u64, Client>,
    next: u64,
    view: Option<View>,
    /// What was asked and answered before `view` in this conversation.
    earlier: Vec<Value>,
    task: Option<Task>,
    answer: Option<(u64, Answer)>,
    /// Process groups to stop with the task.
    groups: Vec<i32>,
    last_undo: Option<(i64, String)>,
    /// What the card's undo button took back since the agent last heard.
    undone: Option<String>,
    quiet_since: Option<Instant>,
    /// The agent and model she thinks with, as the card names them.
    mind: String,
    /// The agent she thinks with, by its id, and how hard it was told to think.
    agent: String,
    effort: String,
    /// The conversation on the card, by the number of its first task.
    chat: Option<i64>,
    /// What her hearing is doing: "listening", "hearing", "reading" or nothing.
    ear: &'static str,
    /// What she waits to hear: "waiting", "stop-or-go", "yes-or-no" or nothing.
    notice: &'static str,
    /// Somebody is speaking, or she was told to wait: no new step begins.
    held: bool,
    /// This request is answered aloud as well.
    aloud: bool,
    speaking: bool,
    /// What can be clicked in the shell's see-through layers, as it last said.
    areas: Option<Value>,
    /// Scheduled jobs waiting in the queue or running right now.
    active_jobs: Vec<String>,
}

impl State {
    /// The conversation before the view. Sent only when it changes, because the
    /// view itself is sent for every few words she says.
    fn conversation(&self) -> Value {
        json!({"type": "earlier", "turns": self.earlier})
    }

    /// Moves the last request into the conversation behind the next one.
    fn turn_page(&mut self) {
        if let Some(view) = self.view.take() {
            self.earlier.push(view.turn());
            if self.earlier.len() > TURNS {
                self.earlier.remove(0);
            }
        }
    }

    /// The view, while it is the running task's. The user may have opened another
    /// conversation, which a task that is still stopping must leave alone.
    fn live(&mut self) -> Option<&mut View> {
        let ours = self.task.as_ref().is_none_or(|t| t.job.is_none() && Some(t.chat) == self.chat);
        self.view.as_mut().filter(|_| ours)
    }

    /// The view as it is now, with the agent's name on it.
    fn shown(&self) -> Value {
        let mut view = self.view.as_ref().map_or_else(|| json!({"type": "view", "mood": "hello"}), View::json);
        view["mind"] = self.mind.as_str().into();
        view["agent"] = self.agent.as_str().into();
        view["effort"] = self.effort.as_str().into();
        view["chat"] = self.chat.into();
        view["ear"] = self.ear.into();
        view["notice"] = self.notice.into();
        view["speaking"] = self.speaking.into();
        view["hands"] = self.task.as_ref().is_some_and(|t| t.used_hands).into();
        view
    }
}

/// How much of a conversation the card can scroll back through.
const TURNS: usize = 40;

/// Everything the card draws of the latest request. It is sent whole, so a card that opens late, or
/// a shell that restarted, is never out of step.
#[derive(Clone)]
struct View {
    mood: &'static str,
    asked: String,
    steps: Vec<Value>,
    question: Option<Value>,
    said: String,
    note: String,
    undo: bool,
}

impl View {
    /// What is kept of it once it is over.
    fn turn(&self) -> Value {
        json!({"asked": self.asked, "steps": self.steps, "said": self.said, "note": self.note})
    }

    fn json(&self) -> Value {
        json!({"type": "view", "mood": self.mood, "asked": self.asked, "steps": self.steps, "question": self.question, "said": self.said, "note": self.note, "undo": self.undo})
    }
}

pub struct Hub {
    pub home: PathBuf,
    pub root: PathBuf,
    state: Mutex<State>,
    wake: Condvar,
    memory: Mutex<Memory>,
    history: Mutex<History>,
    schedules: Mutex<jobs::Schedules>,
    /// One question at a time, however many tools the agent runs at once.
    asking: Mutex<()>,
    requests: mpsc::Sender<Request>,
    voice: OnceLock<Voice>,
    interrupt: Mutex<Option<Box<dyn Fn() + Send>>>,
}

pub enum Request {
    /// What was asked, and whether it was said rather than typed.
    Ask(String, bool),
    /// A scheduled job running on its own, in a chat of its own.
    Job(Job),
    /// Forget the conversation, or start with another agent. Either way the
    /// next request starts the agent anew.
    Fresh,
}

fn lock<T>(of: &Mutex<T>) -> MutexGuard<'_, T> {
    of.lock().unwrap_or_else(|broken| broken.into_inner())
}

/// A step on the card, which the tool must end one way or the other.
pub struct Step<'a> {
    hub: &'a Hub,
    index: Option<usize>,
    what: String,
    level: &'static str,
    answer: &'static str,
}

impl Step<'_> {
    pub fn done(self, said: String) -> Result<String> {
        self.hub.end_step(&self, "done", &said);
        Ok(said)
    }

    pub fn failed(self, why: anyhow::Error) -> Result<String> {
        self.hub.end_step(&self, "failed", &format!("{why:#}"));
        Err(why)
    }
}

/// Keeps a process group on the list to stop until its command has ended.
pub struct Running<'a>(&'a Hub, i32);

impl Drop for Running<'_> {
    fn drop(&mut self) {
        lock(&self.0.state).groups.retain(|g| *g != self.1);
    }
}

impl Hub {
    pub fn new(home: PathBuf, root: PathBuf, requests: mpsc::Sender<Request>) -> Result<Self> {
        let mind = std::fs::read_to_string(root.join("agent/mind"))
            .unwrap_or_else(|_| crate::minds::chosen(&home).map_or_else(String::new, |a| a.name.into()));
        let (agent, effort) = crate::minds::chosen(&home)
            .map(|a| (a.id.to_owned(), crate::minds::chosen_effort(&home, a)))
            .unwrap_or_default();
        Ok(Self {
            memory: Mutex::new(Memory::open(&root)?),
            history: Mutex::new(History::open(&root, crate::minds::history_days(&home))?),
            schedules: Mutex::new(jobs::Schedules::open(&root)?),
            home,
            root,
            state: Mutex::new(State { quiet_since: Some(Instant::now()), mind, agent, effort, ..State::default() }),
            wake: Condvar::new(),
            asking: Mutex::new(()),
            requests,
            voice: OnceLock::new(),
            interrupt: Mutex::new(None),
        })
    }

    fn state(&self) -> MutexGuard<'_, State> {
        lock(&self.state)
    }

    // Clients

    pub fn join(&self, out: UnixStream, card: bool) -> u64 {
        let _ = out.set_write_timeout(Some(TIMEOUT));
        let mut state = self.state();
        state.next += 1;
        let id = state.next;
        let mut client = Client { out, card, open: card };
        let view = state.shown();
        let earlier = state.conversation();
        if writeln!(client.out, "{earlier}\n{view}").is_ok() {
            state.clients.insert(id, client);
        }
        state.quiet_since = None;
        id
    }

    pub fn leave(&self, id: u64) {
        let mut state = self.state();
        state.clients.remove(&id);
        if state.clients.is_empty() && state.task.is_none() && state.active_jobs.is_empty() {
            state.quiet_since = Some(Instant::now());
        }
        self.wake.notify_all();
    }

    /// Sends one message to everyone, dropping whoever no longer reads.
    fn tell(state: &mut State) {
        let view = state.shown();
        Self::send(state, &view);
    }

    fn send(state: &mut State, message: &Value) {
        let line = format!("{message}\n");
        state.clients.retain(|_, c| c.out.write_all(line.as_bytes()).is_ok());
    }

    fn change(&self, change: impl FnOnce(&mut View)) {
        let mut state = self.state();
        if let Some(view) = state.live() {
            change(view);
            Self::tell(&mut state);
        }
    }

    /// Returns once nobody has needed the helper for a while.
    pub fn wait_until_idle(&self) {
        let mut state = self.state();
        loop {
            let left = match state.quiet_since {
                Some(since) if since.elapsed() >= IDLE => return,
                Some(since) => IDLE - since.elapsed(),
                None => Duration::from_secs(3600),
            };
            state = self.wake.wait_timeout(state, left).unwrap_or_else(|b| b.into_inner()).0;
        }
    }

    // Tasks

    /// Takes a request from the user. One that arrives during a task takes its place.
    pub fn ask(&self, text: String, talked: bool) {
        if self.in_job() {
            // Sent first, so that it is what comes after the job.
            let _ = self.requests.send(Request::Ask(text, talked));
            self.halt(true);
        } else {
            self.stop();
            let _ = self.requests.send(Request::Ask(text, talked));
        }
    }

    /// Whether the card is on the screen, as the shell says.
    pub fn card_open(&self, id: u64, open: bool) {
        if let Some(client) = self.state().clients.get_mut(&id) {
            client.open = client.card && open;
        }
    }

    pub fn fresh(&self) {
        self.stop();
        let _ = self.requests.send(Request::Fresh);
        let mut state = self.state();
        state.view = None;
        state.earlier.clear();
        state.undone = None;
        state.chat = None;
        let earlier = state.conversation();
        Self::send(&mut state, &earlier);
        Self::tell(&mut state);
    }

    /// The user's past conversations, for the card's list.
    pub fn chats(&self) -> Result<Value> {
        Ok(json!({"type": "chats", "chats": lock(&self.history).chats()?}))
    }

    /// Puts a past conversation back on the card, to go on with.
    pub fn open_chat(&self, chat: i64) -> Result<()> {
        let mut turns = lock(&self.history).turns(chat, TURNS)?;
        let last = turns.pop().context("That conversation is gone")?;
        self.fresh();
        let mut state = self.state();
        let text = |key: &str| last[key].as_str().unwrap_or_default().to_owned();
        state.view = Some(View {
            mood: "done",
            asked: text("asked"),
            steps: last["steps"].as_array().cloned().unwrap_or_default(),
            question: None,
            said: text("said"),
            note: text("note"),
            undo: false,
        });
        state.earlier = turns;
        state.chat = Some(chat);
        let earlier = state.conversation();
        Self::send(&mut state, &earlier);
        Self::tell(&mut state);
        Ok(())
    }

    pub fn begin(&self, request: &str, agent: &str, talked: bool) -> Result<i64> {
        let chat = self.state().chat;
        let id = lock(&self.history).start(agent, request, chat)?;
        let undo = Undo::new(&self.root.join("undo"), id);
        let aloud = self.voice.get().is_some_and(|v| v.wanted(talked));
        let mut state = self.state();
        state.aloud = aloud;
        let chat = chat.unwrap_or(id);
        state.chat = Some(chat);
        state.task = Some(Task {
            id,
            chat,
            request: request.to_owned(),
            allowed: false,
            stopped: false,
            pointer: None,
            used_hands: false,
            refused: 0,
            pictures: false,
            own_open: false,
            undo,
            started: Instant::now(),
            notified: false,
            job: None,
        });
        state.agent = agent.to_owned();
        state.quiet_since = None;
        state.turn_page();
        let earlier = state.conversation();
        Self::send(&mut state, &earlier);
        state.view = Some(View {
            mood: "working",
            asked: request.to_owned(),
            steps: vec![],
            question: None,
            said: String::new(),
            note: String::new(),
            undo: false,
        });
        Self::tell(&mut state);
        Ok(id)
    }

    /// Begins a scheduled job in its own chat without touching the card or the user's conversation.
    pub fn begin_job(&self, job: &Job) -> Result<i64> {
        let id = lock(&self.history).start(&job.agent, &job.request, None)?;
        let undo = Undo::new(&self.root.join("undo"), id);
        let mut state = self.state();
        state.aloud = false;
        state.quiet_since = None;
        state.task = Some(Task {
            id,
            chat: id,
            request: job.request.clone(),
            allowed: false,
            stopped: false,
            pointer: None,
            used_hands: false,
            refused: 0,
            pictures: false,
            own_open: false,
            undo,
            started: Instant::now(),
            notified: false,
            job: Some(JobRun {
                id: job.id.clone(),
                title: job.title.clone(),
                once: job.once,
                waiting: None,
                again: false,
            }),
        });
        Ok(id)
    }

    pub fn in_job(&self) -> bool {
        self.state().task.as_ref().is_some_and(|t| t.job.is_some())
    }

    pub fn list_jobs(&self) -> Result<Vec<Job>> {
        lock(&self.schedules).list()
    }

    pub fn find_job(&self, id: &str) -> Result<Option<Job>> {
        if !jobs::valid_id(id) {
            return Ok(None);
        }
        lock(&self.schedules).get(id)
    }

    pub fn schedule_job(&self, title: &str, request: &str, schedule: &jobs::Schedule) -> Result<Job> {
        let agent =
            self.agent().or_else(|| crate::minds::chosen(&self.home)).context("Choose who I think with first.")?;
        let model = crate::minds::chosen_model(&self.home, agent);
        lock(&self.schedules).create(&self.home, title, request, schedule, agent.id, &model)
    }

    pub fn cancel_job(&self, id: &str) -> Result<Job> {
        lock(&self.schedules).cancel(&self.home, id)
    }

    pub fn pause_job(&self, id: &str, paused: bool) -> Result<()> {
        lock(&self.schedules).set_paused(id, paused)
    }

    /// Accepts a job trigger only if it exists, is not paused, and is due or came from its unit.
    pub fn start_job(&self, id: &str, cgroup: &str) -> Result<()> {
        if !jobs::valid_id(id) {
            bail!("That is not a valid job id.");
        }
        let job = lock(&self.schedules).get(id)?.context("There is no scheduled job with that id.")?;
        let from_unit = jobs::from_job_unit(cgroup, id);
        let once_at = if job.once && !from_unit { jobs::timestamp_epoch(&job.calendar) } else { None };
        let last_trigger = if !job.once && !from_unit { jobs::last_trigger(&job.id) } else { None };
        let check = jobs::DueCheck {
            now: crate::store::now(),
            paused: job.paused,
            last_run: job.last_run,
            once_at,
            last_trigger,
            from_unit,
        };
        if !jobs::is_due(&check) {
            bail!("That job is not due to run now.");
        }
        let mut state = self.state();
        if state.active_jobs.contains(&job.id) {
            bail!("That job is already running or waiting.");
        }
        state.active_jobs.push(job.id.clone());
        state.quiet_since = None;
        let id = job.id.clone();
        drop(state);
        // Never calls stop(): a scheduled job waits behind any request the user has going.
        if self.requests.send(Request::Job(job)).is_err() {
            self.job_left(&id);
            bail!("Jill's helper is stopping.");
        }
        Ok(())
    }

    /// Runs what a scheduled job was waiting to do as the user's own request,
    /// now that they are here to be asked.
    pub fn take_job(&self, id: &str) -> Result<()> {
        let job = self.find_job(id)?.context("That job is gone.")?;
        if job.once {
            // One that was missed still has its timer.
            lock(&self.schedules).cancel(&self.home, id)?;
        }
        self.ask(job.request, false);
        Ok(())
    }

    pub fn job_left(&self, id: &str) {
        let mut state = self.state();
        state.active_jobs.retain(|j| j != id);
        if state.clients.is_empty() && state.task.is_none() && state.active_jobs.is_empty() {
            state.quiet_since = Some(Instant::now());
        }
        self.wake.notify_all();
    }

    /// Ends the task, saying what was refused or failed whatever the agent says.
    /// True for a scheduled job that made way for the user.
    pub fn end(&self, result: Result<String>) -> bool {
        let mut state = self.state();
        let Some(task) = state.task.take() else { return false };
        if task.used_hands {
            crate::hands::let_go();
        }
        let job = task.job;
        let again = job.as_ref().is_some_and(|j| j.again);
        if let Some(job) = job.as_ref().filter(|_| !again) {
            state.active_jobs.retain(|j| j != &job.id);
        }
        let ours = job.is_none() && Some(task.chat) == state.chat;
        let failed = if ours {
            state.view.as_ref().map_or(0, |v| v.steps.iter().filter(|s| s["state"] == "failed").count())
        } else {
            0
        };
        let (mood, how, said) = match result {
            _ if task.stopped => ("stopped", "stopped", String::from("Stopped.")),
            Ok(said) => ("done", "done", said),
            Err(e) => ("trouble", "failed", format!("{e:#}")),
        };
        let mut notes = vec![];
        if task.refused > 0 {
            notes.push(if task.refused == 1 {
                "One step was not allowed, and did not run.".into()
            } else {
                format!("{} steps were not allowed, and did not run.", task.refused)
            });
        }
        if failed > 0 {
            notes.push(if failed == 1 { "One step failed.".into() } else { format!("{failed} steps failed.") });
        }
        let can_undo = job.is_none() && task.undo.helps();
        if can_undo {
            state.last_undo = Some((task.id, task.request.clone()));
        }
        if let Some(view) = state.view.as_mut().filter(|_| ours) {
            view.mood = mood;
            view.question = None;
            view.said = said.clone();
            view.note = notes.join(" ");
            view.undo = can_undo && !task.used_hands;
            for step in &mut view.steps {
                if step["state"] == "running" {
                    step["state"] = "stopped".into();
                }
            }
            Self::tell(&mut state);
        }
        if state.clients.is_empty() && state.active_jobs.is_empty() {
            state.quiet_since = Some(Instant::now());
        }
        let card_connected = state.clients.values().any(|c| c.open);
        let long_notify = job.is_none()
            && !card_connected
            && !task.notified
            && mood != "stopped"
            && task.started.elapsed() >= LONG_JOB;
        let aloud = state.aloud && ours && mood != "stopped";
        let turn = state.view.as_ref().filter(|_| ours).map(View::turn);
        drop(state);
        let history_how = match &job {
            Some(job) if job.waiting.is_some() => "waiting",
            _ => how,
        };
        if let Err(e) = lock(&self.history).end(task.id, history_how, &said, turn) {
            eprintln!("jill: couldn't save the history: {e:#}");
        }
        if let Some(job) = job.filter(|_| !again) {
            let result_line = match &job.waiting {
                Some(wanted) => format!("waiting: {wanted}"),
                None if mood == "stopped" => "stopped".into(),
                None => format!("{how}: {}", tools::one_line(&said, 160)),
            };
            if let Err(e) = lock(&self.schedules).record_run(&job.id, &result_line) {
                eprintln!("jill: couldn't save the job result: {e:#}");
            }
            if job.once {
                jobs::remove_units(&self.home, &job.id);
                if job.waiting.is_none() {
                    let _ = lock(&self.schedules).delete(&job.id);
                }
            }
            if job.waiting.is_none() {
                let body = if mood == "stopped" { "Stopped.".to_owned() } else { tools::one_line(&said, 200) };
                jobs::notify(&format!("Jill: {}", job.title), if body.is_empty() { "Done." } else { &body }, None);
            }
        } else if long_notify {
            let headline = if mood == "trouble" { "Jill ran into a problem" } else { "Jill finished" };
            jobs::notify(headline, if said.trim().is_empty() { "Done." } else { &said }, None);
        }
        if aloud {
            self.speak(&format!("{said}\n{}", notes.join(" ")));
        }
        undo::trim(&self.root.join("undo"));
        self.wake.notify_all();
        again
    }

    pub fn on_stop(&self, interrupt: Option<Box<dyn Fn() + Send>>) {
        *lock(&self.interrupt) = interrupt;
    }

    /// Stops the task: its question, its commands and the agent.
    pub fn stop(&self) {
        self.halt(false);
    }

    /// Stops what is running, or only a scheduled job, which then starts over.
    fn halt(&self, for_user: bool) {
        self.hush();
        {
            let mut state = self.state();
            let Some(task) = &mut state.task else { return };
            if task.stopped || for_user && task.job.is_none() {
                return;
            }
            if let Some(job) = &mut task.job {
                job.again = for_user;
            }
            task.stopped = true;
            for group in &state.groups {
                tools::stop_group(*group);
            }
            self.wake.notify_all();
        }
        if let Some(interrupt) = &*lock(&self.interrupt) {
            interrupt();
        }
    }

    pub fn stopped(&self) -> bool {
        self.state().task.as_ref().is_none_or(|t| t.stopped)
    }

    pub fn task_id(&self) -> Option<i64> {
        self.state().task.as_ref().filter(|t| !t.stopped).map(|t| t.id)
    }

    /// Keep another tool's Allow button off the card while sending input.
    pub fn using_hands(&self) -> Result<MutexGuard<'_, ()>> {
        self.asking.try_lock().ok().context("There's another question on the card.")
    }

    /// Asks the shell what can be clicked in its layers right now. Null when it
    /// doesn't say, and then a whole layer counts.
    pub fn areas(&self) -> Value {
        self.state().areas = None;
        self.tell_card(&json!({"type": "areas"}));
        let (mut state, _) = self
            .wake
            .wait_timeout_while(self.state(), Duration::from_millis(500), |s| s.areas.is_none())
            .unwrap_or_else(|b| b.into_inner());
        state.areas.take().unwrap_or_default()
    }

    pub fn has_areas(&self, areas: Value) {
        self.state().areas = Some(areas);
        self.wake.notify_all();
    }

    pub fn pointer(&self, id: i64, here: (i64, i64), next: (i64, i64)) -> Result<()> {
        let mut state = self.state();
        let task = state.task.as_mut().filter(|t| t.id == id && !t.stopped).context("The task stopped.")?;
        if task.pointer.is_some_and(|last| last != here) {
            drop(state);
            self.stop();
            bail!("The pointer moved, so I stopped.");
        }
        task.pointer = Some(next);
        if !std::mem::replace(&mut task.used_hands, true) {
            Self::tell(&mut state);
        }
        Ok(())
    }

    pub fn running(&self, group: i32) -> Running<'_> {
        let mut state = self.state();
        state.groups.push(group);
        if state.task.as_ref().is_none_or(|t| t.stopped) {
            tools::stop_group(group);
        }
        Running(self, group)
    }

    pub fn request(&self) -> String {
        self.state().task.as_ref().map(|t| t.request.clone()).unwrap_or_default()
    }

    /// Names the agent and model on the card, and keeps it for the next time
    /// the helper starts, before the agent has said so itself.
    pub fn thinks_with(&self, mind: &str, pictures: bool) {
        let mut state = self.state();
        if let Some(task) = &mut state.task {
            task.pictures = pictures;
            if task.job.is_some() {
                return;
            }
        }
        if state.mind != mind {
            state.mind = mind.to_owned();
            let _ = std::fs::write(self.root.join("agent/mind"), mind);
            Self::tell(&mut state);
        }
    }

    pub fn pictures(&self) -> bool {
        self.state().task.as_ref().is_some_and(|t| t.pictures && !t.stopped)
    }

    /// Has the next request start with whatever agent and model are chosen by
    /// then. One that is running finishes with its own.
    pub fn change_mind(&self, agent: &str, mind: &str, effort: &str) {
        let _ = self.requests.send(Request::Fresh);
        {
            let mut state = self.state();
            state.agent = agent.to_owned();
            state.effort = effort.to_owned();
            state.mind = mind.to_owned();
            let _ = std::fs::write(self.root.join("agent/mind"), mind);
            Self::tell(&mut state);
        }
    }

    /// Sends something only the card may have.
    pub fn tell_card(&self, message: &Value) {
        let line = format!("{message}\n");
        self.state().clients.retain(|_, c| !c.card || c.out.write_all(line.as_bytes()).is_ok());
    }

    /// The conversation so far, for an agent that was not there for it.
    pub fn story(&self) -> String {
        let state = self.state();
        let turns = &state.earlier[state.earlier.len().saturating_sub(12)..];
        let part = |turn: &Value, key: &str| tools::one_line(turn[key].as_str().unwrap_or_default(), 1500);
        turns.iter().map(|t| format!("User: {}\nJill: {}\n", part(t, "asked"), part(t, "said"))).collect()
    }

    /// The agent at work on the request.
    pub fn agent(&self) -> Option<&'static crate::minds::Agent> {
        crate::minds::agent(&self.state().agent)
    }

    pub fn own_open(&self) -> bool {
        self.state().task.as_ref().is_some_and(|t| t.own_open && !t.stopped)
    }

    pub fn open_own(&self) {
        if let Some(task) = &mut self.state().task {
            task.own_open = true;
        }
    }

    // Speaking

    pub fn set_voice(&self, voice: Voice) {
        let _ = self.voice.set(voice);
    }

    fn speak(&self, text: &str) {
        if let Some(voice) = self.voice.get() {
            voice.say(text);
        }
    }

    pub fn hush(&self) {
        if let Some(voice) = self.voice.get() {
            voice.hush();
        }
    }

    /// Loads her voice while the user is still talking.
    pub fn clear_throat(&self) {
        if let Some(voice) = self.voice.get() {
            voice.ready();
        }
    }

    /// Whether she has asked if she should stop.
    pub fn unsure(&self) -> bool {
        self.state().notice == "stop-or-go"
    }

    pub fn speaking(&self) -> bool {
        self.voice.get().is_some_and(Voice::speaking)
    }

    pub fn voice(&self) -> Option<&Voice> {
        self.voice.get()
    }

    pub fn speaks(&self, speaking: bool) {
        let mut state = self.state();
        if state.speaking != speaking {
            state.speaking = speaking;
            Self::tell(&mut state);
        }
    }

    // Hearing

    pub fn hears(&self, ear: &'static str) {
        let mut state = self.state();
        if ear.is_empty() {
            state.notice = "";
        }
        if state.ear != ear {
            state.ear = ear;
            Self::tell(&mut state);
        }
    }

    pub fn notice(&self, notice: &'static str) {
        let mut state = self.state();
        if state.notice != notice {
            state.notice = notice;
            Self::tell(&mut state);
        }
    }

    /// Keeps the next step from beginning, or lets it.
    pub fn hold(&self, held: bool) {
        if let Some(voice) = self.voice.get() {
            voice.wait(held);
        }
        self.state().held = held;
        self.wake.notify_all();
    }

    pub fn busy(&self) -> bool {
        self.state().task.is_some()
    }

    /// The question on the card, if there is one.
    pub fn open_question(&self) -> Option<u64> {
        self.state().live()?.question.as_ref()?["id"].as_u64()
    }

    /// Says on the card what went wrong outside of any task.
    pub fn trouble(&self, why: &str) {
        let mut state = self.state();
        if state.task.is_some() {
            return;
        }
        state.turn_page();
        state.view = Some(View {
            mood: "trouble",
            asked: String::new(),
            steps: vec![],
            question: None,
            said: why.to_owned(),
            note: String::new(),
            undo: false,
        });
        let earlier = state.conversation();
        Self::send(&mut state, &earlier);
        Self::tell(&mut state);
    }

    /// What Jill is saying, as it grows.
    pub fn say(&self, text: &str) {
        self.change(|view| view.said = text.to_owned());
    }

    /// A step the agent takes with its own reading tools.
    pub fn looked(&self, why: &str) {
        self.change(|view| view.steps.push(json!({"why": why, "what": "", "state": "done"})));
    }

    // Asking

    /// Puts a step on the card and, if the rules want it, waits for the user.
    pub fn permit(&self, ask: Ask) -> Result<Step<'_>> {
        self.step(ask, false, false)
    }

    /// Same as `permit`, for actions Jill herself records in Undo so `ask: "loose"` can skip asking.
    pub fn permit_undoable(&self, ask: Ask) -> Result<Step<'_>> {
        self.step(ask, false, true)
    }

    /// A change the user already agreed to when they opened the agent's own tool.
    pub fn permit_open(&self, what: &str) -> Result<Step<'_>> {
        self.step(Ask { level: Level::Major, title: "Change this file", why: "", what, note: "" }, true, false)
    }

    fn step(&self, ask: Ask, agreed: bool, undoable: bool) -> Result<Step<'_>> {
        let level = match &ask.level {
            Level::Free => "free",
            Level::Major => "major",
            Level::Each(_) => "each",
            Level::Admin => "admin",
            Level::Never(_) => "never",
        };
        let title = if ask.why.is_empty() { ask.title.trim_end_matches('?') } else { ask.why };
        let mut state = self.state();
        let is_job = state.task.as_ref().is_some_and(|t| t.job.is_some());
        if !is_job {
            while state.held && state.task.as_ref().is_some_and(|t| !t.stopped) {
                state = self.wake.wait(state).unwrap_or_else(|b| b.into_inner());
            }
        }
        if state.task.is_none() {
            bail!("There is no task running");
        }
        if state.task.as_ref().unwrap().stopped {
            bail!("The user stopped this task. Do nothing more");
        }
        let index = if is_job {
            None
        } else {
            let view = state.view.as_mut().context("no card")?;
            view.steps.push(json!({"why": title, "what": ask.what, "state": "running"}));
            let index = view.steps.len() - 1;
            Self::tell(&mut state);
            Some(index)
        };
        drop(state);

        let step = |answer| Step { hub: self, index, what: ask.what.to_owned(), level, answer };
        if is_job {
            return match &ask.level {
                Level::Free => Ok(step("not asked")),
                Level::Never(why) => {
                    self.refuse(&step("refused"));
                    bail!("Not allowed: {why}");
                }
                Level::Major | Level::Each(_) | Level::Admin => {
                    let wanted = jobs::waiting_summary(title, ask.what);
                    self.end_step(&step("waiting"), "waiting", "did not run");
                    let notify_title = {
                        let mut state = self.state();
                        if let Some(task) = &mut state.task {
                            if !task.stopped {
                                task.refused += 1;
                            }
                            if let Some(job) = &mut task.job
                                && job.waiting.is_none()
                            {
                                job.waiting = Some(wanted.clone());
                                Some((job.id.clone(), job.title.clone()))
                            } else {
                                None
                            }
                        } else {
                            None
                        }
                    };
                    if let Some((id, title)) = notify_title {
                        jobs::notify(&format!("Jill needs you: {title}"), &wanted, Some(&id));
                    }
                    bail!(
                        "This is a scheduled job, so it cannot ask the user and did not run. It is recorded as waiting for the user."
                    );
                }
            };
        }
        let mode = crate::minds::ask_mode(&self.home);
        let answer = match &ask.level {
            Level::Free => return Ok(step("not asked")),
            Level::Never(why) => {
                self.refuse(&step("refused"));
                bail!("Not allowed: {why}");
            }
            Level::Major if agreed => return Ok(step("yes, to the agent's own tool")),
            Level::Major if undoable && mode == AskMode::Loose => return Ok(step("not asked")),
            Level::Major => self.question(&ask, mode != AskMode::Strict, ask.note),
            Level::Each(why) => self.question(&ask, false, &[*why, ask.note].join(" ")),
            Level::Admin => {
                self.question(&ask, false, "This needs an administrator. The system asks for your password next.")
            }
        };
        match answer {
            Answer::Task => Ok(step("yes, for the task")),
            Answer::Once => Ok(step("yes, once")),
            Answer::No => {
                self.refuse(&step("no"));
                Err(anyhow!("The user said no. It did not run. Do not try another way to do the same"))
            }
        }
    }

    fn refuse(&self, step: &Step) {
        self.end_step(step, "refused", "did not run");
        // What a stop cut short was not refused.
        if let Some(task) = &mut self.state().task
            && !task.stopped
        {
            task.refused += 1;
        }
    }

    fn question(&self, ask: &Ask, for_task: bool, note: &str) -> Answer {
        let _one = lock(&self.asking);
        let mut state = self.state();
        match &state.task {
            Some(task) if task.stopped => return Answer::No,
            Some(task) if for_task && task.allowed => return Answer::Task,
            None => return Answer::No,
            _ => {}
        }
        let task = state.task.as_ref().unwrap().id;
        // The user may move the mouse to answer the question.
        state.task.as_mut().unwrap().pointer = None;
        state.next += 1;
        let id = state.next;
        state.answer = None;
        let choices = if for_task {
            json!([{"id": "task", "label": "Allow"}, {"id": "once", "label": "Only this step"}, {"id": "no", "label": "Don't allow"}])
        } else {
            json!([{"id": "once", "label": "Allow once"}, {"id": "no", "label": "Don't allow"}])
        };
        let show = |state: &mut State, mood: &'static str, question: Option<Value>| {
            if let Some(view) = &mut state.view {
                view.mood = mood;
                view.question = question;
                Self::tell(state);
            }
        };
        let note = if crate::minds::approve_aloud(&self.home) {
            note.trim().to_owned()
        } else if note.trim().is_empty() {
            "Use the button to allow.".to_owned()
        } else {
            format!("{}\nUse the button to allow.", note.trim())
        };
        show(
            &mut state,
            "asking",
            Some(
                json!({"id": id, "title": ask.title, "why": ask.why, "what": ask.what, "note": note, "choices": choices}),
            ),
        );
        if !state.clients.values().any(|c| c.card) {
            // Nobody can see the question: open the card.
            let _ = std::process::Command::new("anarchy-shell")
                .args(["-q", "shell", "summon", "anarchy.jill"])
                .spawn()
                .map(|mut c| std::thread::spawn(move || c.wait()));
            if let Some(task) = &mut state.task
                && !task.notified
                && task.started.elapsed() >= LONG_JOB
            {
                task.notified = true;
                jobs::notify("Jill needs your answer", ask.title, None);
            }
        }
        if state.aloud {
            self.speak(&format!("{}\n{}", ask.title, ask.why));
        }
        let until = Instant::now() + PATIENCE;
        let answer = loop {
            if let Some((of, answer)) = state.answer.take()
                && of == id
            {
                break answer;
            }
            let left = until.saturating_duration_since(Instant::now());
            if left.is_zero() || state.task.as_ref().is_none_or(|t| t.stopped || t.id != task) {
                break Answer::No;
            }
            state = self.wake.wait_timeout(state, left).unwrap_or_else(|b| b.into_inner()).0;
        };
        self.hush();
        if answer == Answer::Task
            && for_task
            && let Some(task) = &mut state.task
        {
            task.allowed = true;
        }
        show(&mut state, "working", None);
        answer
    }

    /// An answer from the card, which counts only for the question it names.
    pub fn answer(&self, id: u64, choice: &str) {
        let answer = match choice {
            "task" => Answer::Task,
            "once" => Answer::Once,
            _ => Answer::No,
        };
        self.state().answer = Some((id, answer));
        self.wake.notify_all();
    }

    fn end_step(&self, step: &Step, how: &str, result: &str) {
        if let Some(index) = step.index {
            self.change(|view| {
                if let Some(one) = view.steps.get_mut(index) {
                    one["state"] = how.into();
                }
            });
        }
        let task = self.state().task.as_ref().map(|t| t.id);
        if let Some(task) = task
            && let Err(e) = lock(&self.history).action(
                task,
                &step.what,
                step.level,
                step.answer,
                &format!("{how}: {}", tools::one_line(result, 300)),
            )
        {
            eprintln!("jill: couldn't save the history: {e:#}");
        }
    }

    // Undo and memory

    pub fn with_undo<T>(&self, act: impl FnOnce(&mut Undo) -> Result<T>) -> Result<T> {
        // The task's own list is taken out while in use, so a long copy does
        // not hold up the card.
        let (id, mut undo) = {
            let mut state = self.state();
            let root = self.root.join("undo");
            let task = state.task.as_mut().context("There is no task running")?;
            (task.id, std::mem::replace(&mut task.undo, Undo::new(&root, task.id)))
        };
        let result = act(&mut undo);
        if let Some(task) = &mut self.state().task
            && task.id == id
        {
            task.undo = undo;
        }
        result
    }

    pub fn last_undo(&self) -> Option<(i64, String)> {
        self.state().last_undo.clone()
    }

    /// Takes the last task back and says how it went.
    pub fn undo(&self) -> Result<String> {
        let (id, _) = self.state().last_undo.take().context("There is nothing to undo")?;
        let (done, left) = Undo::load(&self.root.join("undo"), id)?.run()?;
        let said = match (done, left.len()) {
            (0, _) => format!("Nothing could be taken back. {}", left.join(". ")),
            (_, 0) => "It's all as it was before.".to_owned(),
            _ => format!("Taken back, except this. {}", left.join(". ")),
        };
        Ok(said)
    }

    /// The card's own undo button.
    pub fn undo_from_card(&self) {
        if self.state().task.is_some() {
            return;
        }
        let request = self.last_undo().map(|(_, request)| request);
        let said = self.undo().unwrap_or_else(|e| format!("{e:#}"));
        if let Some(request) = request {
            self.state().undone = Some(format!(
                "The user pressed Undo for \"{request}\". The result: {said} What you know of those files is out of date."
            ));
        }
        self.change(|view| {
            view.said = said;
            view.note = String::new();
            view.undo = false;
        });
    }

    /// Tells the agent, once, of an undo it had no part in.
    pub fn undone(&self) -> Option<String> {
        self.state().undone.take()
    }

    pub fn remember(&self, kind: &str, fact: &str, reason: &str, replaces: Option<i64>) -> Result<i64> {
        let state = self.state();
        let task = state.task.as_ref().map(|t| t.id).context("There is no task running")?;
        let agent = state.agent.clone();
        drop(state);
        lock(&self.memory).remember(kind, fact, &agent, task, reason, replaces)
    }

    pub fn recall(&self, about: &str, most: usize) -> Result<Vec<Fact>> {
        let memory = lock(&self.memory);
        if about.trim().is_empty() {
            Ok(memory.current()?.into_iter().take(most).collect())
        } else {
            memory.recall(about, most)
        }
    }

    /// What goes with each request: the facts that fit it, and always the
    /// user's preferences.
    pub fn facts(&self, request: &str) -> Vec<Fact> {
        if !crate::minds::memory_enabled(&self.home) {
            return vec![];
        }
        let mut facts = self.recall(request, 8).unwrap_or_default();
        for fact in self.recall("", 200).unwrap_or_default() {
            if facts.len() < 20 && fact.kind == "preference" && !facts.contains(&fact) {
                facts.push(fact);
            }
        }
        facts
    }

    pub fn memory_entries(&self) -> Result<Vec<MemoryEntry>> {
        lock(&self.memory).entries()
    }

    pub fn export_memory(&self, path: &Path) -> Result<usize> {
        lock(&self.memory).export_markdown(path)
    }

    pub fn forget(&self, id: i64) -> Result<()> {
        self.forget_many(&[id])
    }

    pub fn forget_many(&self, ids: &[i64]) -> Result<()> {
        lock(&self.memory).forget_many(ids)?;
        // Drop the live agent so it cannot keep using deleted facts from its prompt.
        let _ = self.requests.send(Request::Fresh);
        Ok(())
    }

    pub fn clear_memory(&self) -> Result<usize> {
        let count = lock(&self.memory).clear()?;
        let _ = self.requests.send(Request::Fresh);
        Ok(count)
    }

    pub fn clear_history(&self) -> Result<()> {
        self.stop();
        {
            let (mut state, _) = self
                .wake
                .wait_timeout_while(self.state(), Duration::from_secs(5), |s| s.task.is_some())
                .unwrap_or_else(|b| b.into_inner());
            if state.task.is_some() {
                bail!("A task is still stopping. Try again in a moment.");
            }
            let _ = self.requests.send(Request::Fresh);
            state.view = None;
            state.earlier.clear();
            state.undone = None;
            state.chat = None;
            state.last_undo = None;
            let earlier = state.conversation();
            Self::send(&mut state, &earlier);
            Self::tell(&mut state);
        }
        lock(&self.history).clear()?;
        undo::clear(&self.root.join("undo"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_stopping_task_leaves_an_opened_conversation_alone() {
        let dir = tempfile::tempdir().unwrap();
        let hub = Hub::new(dir.path().into(), dir.path().into(), mpsc::channel().0).unwrap();
        let first = hub.begin("one", "claude", false).unwrap();
        hub.end(Ok("1".into()));
        hub.fresh();
        hub.begin("two", "claude", false).unwrap();
        hub.open_chat(first).unwrap();
        hub.say("late words");
        hub.end(Ok("2".into()));
        let shown = hub.state().shown();
        assert_eq!((&shown["asked"], &shown["said"], &shown["mood"]), (&json!("one"), &json!("1"), &json!("done")));
        assert_eq!(hub.begin("three", "codex", false).map(|_| hub.story()).unwrap(), "User: one\nJill: 1\n");
    }

    #[test]
    fn a_conversation_keeps_its_turns_until_a_new_one() {
        let home = std::env::temp_dir().join(format!("jill-hub-{}", std::process::id()));
        std::fs::create_dir_all(home.join("agent")).unwrap();
        let (requests, _kept) = mpsc::channel();
        let hub = Hub::new(home.clone(), home.clone(), requests).unwrap();
        for n in 0..TURNS + 3 {
            hub.begin(&format!("ask {n}"), "claude", false).unwrap();
            hub.end(Ok(format!("answer {n}")));
        }
        let earlier = hub.state().earlier.clone();
        assert_eq!(earlier.len(), TURNS);
        assert_eq!(earlier.last().unwrap()["said"], format!("answer {}", TURNS + 1));
        hub.fresh();
        assert!(hub.state().earlier.is_empty());
        let _ = std::fs::remove_dir_all(home);
    }

    #[test]
    fn a_scheduled_job_only_runs_free_steps_and_keeps_its_own_chat() {
        let dir = tempfile::tempdir().unwrap();
        let hub = Hub::new(dir.path().into(), dir.path().into(), mpsc::channel().0).unwrap();
        hub.begin("one", "claude", false).unwrap();
        hub.end(Ok("1".into()));

        let job = Job {
            id: "abc123def456".into(),
            title: "Check disk".into(),
            request: "Check disk space".into(),
            calendar: "*-*-* 09:00:00".into(),
            once: false,
            created: 1,
            paused: false,
            last_run: None,
            last_result: None,
            agent: "claude".into(),
            model: String::new(),
        };
        hub.begin_job(&job).unwrap();
        assert!(hub.in_job());
        let ok = hub.permit(Ask { level: Level::Free, title: "Look", why: "Look", what: "df -h", note: "" }).unwrap();
        ok.done("fine".into()).unwrap();
        for level in [Level::Major, Level::Each("deletes"), Level::Admin, Level::Never("own")] {
            assert!(hub.permit(Ask { level, title: "Change?", why: "Change", what: "rm x", note: "" }).is_err());
        }
        hub.end(Ok("checked".into()));
        assert!(!hub.in_job());
        let shown = hub.state().shown();
        assert_eq!((&shown["asked"], &shown["said"], &shown["mood"]), (&json!("one"), &json!("1"), &json!("done")));
        hub.begin("two", "claude", false).unwrap();
        assert_eq!(hub.story(), "User: one\nJill: 1\n");
        hub.end(Ok("2".into()));

        hub.begin_job(&job).unwrap();
        hub.ask("three".into(), false);
        assert!(hub.stopped());
        assert!(hub.end(Ok(String::new())), "it starts over after the user's request");
        hub.begin_job(&job).unwrap();
        hub.stop();
        assert!(!hub.end(Ok(String::new())), "a job the user stopped stays stopped");
    }

    #[test]
    fn ask_modes_and_memory_switches_apply_fresh() {
        let dir = tempfile::tempdir().unwrap();
        let home = dir.path();
        std::fs::create_dir_all(home.join(".config/anarchy")).unwrap();
        let hub = std::sync::Arc::new(Hub::new(home.into(), home.into(), mpsc::channel().0).unwrap());
        // Join a fake card so question() never tries to summon anarchy-shell.
        let (card, _peer) = UnixStream::pair().unwrap();
        hub.join(card, true);
        hub.begin("do it", "claude", false).unwrap();
        hub.remember("preference", "Likes dark themes", "the user asked", None).unwrap();
        assert_eq!(hub.facts("theme").len(), 1);

        let answer_next = |choice: &'static str| {
            let hub = hub.clone();
            std::thread::spawn(move || {
                for _ in 0..500 {
                    // Lets go of the state before answering, which needs it too.
                    let question = hub.state().view.as_ref().and_then(|v| v.question.clone());
                    if let Some(q) = question {
                        hub.answer(q["id"].as_u64().unwrap(), choice);
                        return q;
                    }
                    std::thread::sleep(Duration::from_millis(5));
                }
                panic!("question was not asked");
            })
        };

        std::fs::write(home.join(".config/anarchy/jill.json"), r#"{"ask": "loose", "memory": false}"#).unwrap();
        assert!(hub.facts("theme").is_empty());
        // Undoable Major runs without asking in loose mode.
        let step = hub
            .permit_undoable(Ask { level: Level::Major, title: "Move?", why: "", what: "a -> b", note: "" })
            .unwrap();
        step.done("moved".into()).unwrap();
        // Non-undoable Major and Each still ask.
        let ask_major = answer_next("no");
        assert!(hub.permit(Ask { level: Level::Major, title: "Run?", why: "", what: "mkdir x", note: "" }).is_err());
        assert_eq!(ask_major.join().unwrap()["choices"].as_array().unwrap().len(), 3);
        let ask_each = answer_next("no");
        assert!(
            hub.permit_undoable(Ask { level: Level::Each("deletes"), title: "Delete?", why: "", what: "x", note: "" })
                .is_err()
        );
        assert_eq!(ask_each.join().unwrap()["choices"].as_array().unwrap().len(), 2);

        // Strict mode asks every time without offering "Allow" for the whole task.
        std::fs::write(home.join(".config/anarchy/jill.json"), r#"{"ask": "strict", "approve_aloud": false}"#).unwrap();
        let ask_strict = answer_next("no");
        assert!(
            hub.permit_undoable(Ask { level: Level::Major, title: "Move?", why: "", what: "a -> b", note: "" })
                .is_err()
        );
        let q = ask_strict.join().unwrap();
        assert_eq!(q["choices"].as_array().unwrap().len(), 2);
        assert!(q["note"].as_str().unwrap().contains("Use the button"));

        // Clear history removes rows, undo copies, and in-memory state.
        hub.end(Ok("done".into()));
        std::fs::create_dir_all(home.join("undo/1")).unwrap();
        std::fs::write(home.join("undo/1/steps.json"), "[]").unwrap();
        hub.clear_history().unwrap();
        assert!(hub.chats().unwrap()["chats"].as_array().unwrap().is_empty());
        assert!(!home.join("undo/1").exists());
        assert!(hub.state().earlier.is_empty());
        assert!(hub.last_undo().is_none());
    }
}
