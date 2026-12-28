//! Jill's helper.
//!
//! `jill daemon` holds the conversation: the shell's card talks to it, and so
//! does `jill mcp`, which an agent starts to reach Jill's tools. `jill ask`
//! sends a request from a terminal. All of them meet on one socket.

mod acp;
mod claude;
mod codex;
mod ear;
mod echo;
mod hands;
mod hub;
mod jobs;
mod minds;
mod ollama;
mod own;
mod pi;
mod rules;
mod screen;
mod speech;
mod store;
mod tools;
mod undo;
mod voice;
mod wake;
mod wire;
mod words;

use anyhow::{Context, Result, bail};
use ear::{Ear, Key};
use hub::{Hub, Request};
use jobs::Job;
use minds::{Agent, Mind};
use serde_json::{Value, json};
use std::collections::VecDeque;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::fd::{AsRawFd, FromRawFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, mpsc};
use std::time::Duration;

/// The longest message read from a client.
const LINE: u64 = 4 << 20;

fn socket_path() -> Result<PathBuf> {
    Ok(PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").context("XDG_RUNTIME_DIR is not set")?)
        .join("anarchy-jill.sock"))
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let result = match args.first().map(String::as_str) {
        Some("daemon") => daemon(),
        Some("mcp") => mcp(),
        Some("speech") if args.len() == 3 => speech::run(args[1].as_ref(), &args[2]),
        Some("hear") if args.len() == 2 => data().and_then(|root| voice::hear(&root, &args[1])),
        Some("wake") if args.len() == 1 => wake::run(),
        Some("wake") => wake::scores(&args[1..]),
        Some("ask") if args.len() > 1 => ask(&args[1..].join(" ")),
        Some("job") if args.len() == 2 => run_job(&args[1]),
        Some("settings") if args.len() == 1 => cmd_settings(),
        Some("memory") => cmd_memory(&args[1..]),
        Some("history") if args.len() == 2 && args[1] == "clear" => cmd_history_clear(),
        Some("jobs") => cmd_jobs(&args[1..]),
        Some("--version") => {
            println!("jill {}", env!("CARGO_PKG_VERSION"));
            Ok(())
        }
        _ => {
            eprintln!(
                "Usage: jill ask <request>\n       jill job <id>\n       jill settings\n       jill memory list|delete <id>...|clear|export <file>\n       jill history clear\n       jill jobs list|missed|pause|resume|delete <id>\n       jill daemon"
            );
            std::process::exit(2);
        }
    };
    if let Err(e) = result {
        eprintln!("jill: {e:#}");
        std::process::exit(1);
    }
}

// The daemon

fn listener() -> Result<UnixListener> {
    // systemd's socket unit hands the socket over as descriptor 3.
    let ours = std::env::var("LISTEN_PID").is_ok_and(|p| p == std::process::id().to_string());
    if ours && std::env::var("LISTEN_FDS").is_ok_and(|n| n == "1") {
        // SAFETY: systemd passed this descriptor to this process alone.
        let given = unsafe { UnixListener::from_raw_fd(3) };
        // SAFETY: sets a flag on that descriptor, so children do not inherit it.
        unsafe { libc::fcntl(3, libc::F_SETFD, libc::FD_CLOEXEC) };
        return Ok(given);
    }
    let path = socket_path()?;
    if UnixStream::connect(&path).is_ok() {
        bail!("Jill is already running");
    }
    let _ = std::fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    use std::os::unix::fs::PermissionsExt;
    std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600))?;
    Ok(listener)
}

fn random() -> Result<String> {
    let mut bytes = [0u8; 24];
    std::fs::File::open("/dev/urandom")?.read_exact(&mut bytes)?;
    Ok(bytes.iter().map(|b| format!("{b:02x}")).collect())
}

/// Where everything of hers is kept.
fn data() -> Result<PathBuf> {
    let home = PathBuf::from(std::env::var_os("HOME").context("HOME is not set")?).canonicalize()?;
    let data = std::env::var_os("XDG_DATA_HOME")
        .filter(|d| Path::new(d).is_absolute())
        .map_or_else(|| home.join(".local/share"), PathBuf::from);
    Ok(data.join("anarchy/jill"))
}

fn daemon() -> Result<()> {
    let listener = listener()?;
    let home = PathBuf::from(std::env::var_os("HOME").context("HOME is not set")?).canonicalize()?;
    let root = data()?;
    std::fs::create_dir_all(root.join("agent"))?;
    use std::os::unix::fs::PermissionsExt;
    std::fs::set_permissions(&root, std::fs::Permissions::from_mode(0o700))?;

    let (send, requests) = mpsc::channel();
    let hub = Arc::new(Hub::new(home, root, send)?);
    let voice = {
        let hub = hub.clone();
        voice::Voice::new(&hub.home.clone(), &hub.root.clone(), move |speaking| hub.speaks(speaking))
    };
    hub.set_voice(voice);
    let token = random()?;
    let server = json!({
        "command": std::env::current_exe()?, "args": ["mcp"],
        "env": {"JILL_SOCKET": socket_path()?, "JILL_TOKEN": token},
    });
    let ear = Arc::new(Ear::default());
    {
        let (hub, server) = (hub.clone(), server.clone());
        std::thread::spawn(move || work(&hub, &requests, &server));
    }
    {
        let hub = hub.clone();
        std::thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                let (hub, ear, token, server) = (hub.clone(), ear.clone(), token.clone(), server.clone());
                std::thread::spawn(move || serve(&hub, &ear, stream, &token, &server));
            }
        });
    }
    hub.wait_until_idle();
    // The agent goes with this process: it is told when its parent dies.
    Ok(())
}

/// The thread that thinks: one request after another, in one conversation.
fn work(hub: &Hub, requests: &mpsc::Receiver<Request>, server: &Value) {
    let mut mind: Option<Box<dyn Mind>> = None;
    let mut switches = None;
    // Scheduled jobs that made way for the user.
    let mut later: VecDeque<Job> = VecDeque::new();
    loop {
        let request = match requests.try_recv() {
            Ok(request) => request,
            Err(_) => match later.pop_front() {
                Some(job) => Request::Job(job),
                None => match requests.recv() {
                    Ok(request) => request,
                    Err(_) => return,
                },
            },
        };
        match request {
            Request::Fresh => {
                mind = None;
            }
            Request::Job(job) => {
                if let Err(e) = hub.begin_job(&job) {
                    eprintln!("jill: couldn't start job {}: {e:#}", job.id);
                    hub.job_left(&job.id);
                    continue;
                }
                let result = (|| {
                    let agent = minds::agent(&job.agent)
                        .filter(|a| a.installed())
                        .with_context(|| format!("{} isn't installed anymore, so this job couldn't run.", job.agent))?;
                    let model = (!job.model.is_empty()).then(|| job.model.clone());
                    let mut job_mind = minds::start_with(agent, model, false, hub, server)?;
                    hub.on_stop(Some(job_mind.interrupt()));
                    if hub.stopped() {
                        bail!("Stopped");
                    }
                    job_mind.turn(&with_facts(hub, agent, "", &job.request, true), hub)
                })();
                hub.on_stop(None);
                if hub.end(result) {
                    later.push_back(job);
                }
            }
            Request::Ask(text, talked) => {
                let agent = minds::chosen(&hub.home);
                if let Err(e) = hub.begin(&text, agent.map_or("none", |a| a.id), talked) {
                    eprintln!("jill: {e:#}");
                    continue;
                }
                let result = (|| {
                    let Some(agent) = agent else {
                        hub.tell_card(&json!({"type": "pick"}));
                        bail!("Choose who I think with first, and then ask me again.");
                    };
                    let mut story = String::new();
                    // Agents keep the list of tools they got at the start, and
                    // Settings may have chosen another one.
                    let now = Some((agent.id, minds::screen_tools(&hub.home), minds::memory_enabled(&hub.home)));
                    if now != switches {
                        mind = None;
                        switches = now;
                    }
                    if mind.is_none() {
                        let started = minds::start(agent, hub, server);
                        minds::keep_models(
                            &hub.root,
                            agent,
                            started.as_ref().map(|m| (m.models(), m.model())).map_err(|e| anyhow::anyhow!("{e:#}")),
                        );
                        mind = Some(started?);
                        story = hub.story();
                    }
                    let mind = mind.as_mut().unwrap();
                    hub.on_stop(Some(mind.interrupt()));
                    if hub.stopped() {
                        bail!("Stopped");
                    }
                    mind.turn(&with_facts(hub, agent, &story, &text, false), hub)
                })();
                hub.on_stop(None);
                if result.is_err() {
                    // Whatever went wrong, the next request starts clean.
                    mind = None;
                }
                hub.end(result);
            }
        }
    }
}

fn first_line(command: &str, args: &[&str]) -> String {
    let ran = std::process::Command::new(command).args(args).stderr(std::process::Stdio::null()).output();
    ran.ok()
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .and_then(|t| t.lines().next().map(str::to_owned))
        .unwrap_or_default()
}

/// The request, after what Jill should know as she reads it.
fn with_facts(hub: &Hub, agent: &Agent, story: &str, request: &str, is_job: bool) -> String {
    let anarchy = std::env::var("ANARCHY_PATH").unwrap_or_else(|_| "/usr/share/anarchy".into());
    let front = if is_job {
        None
    } else {
        std::process::Command::new("hyprctl")
            .args(["-j", "activewindow"])
            .output()
            .ok()
            .and_then(|o| serde_json::from_slice::<Value>(&o.stdout).ok())
            .and_then(|w| w["class"].as_str().map(str::to_owned))
            .filter(|c| !c.is_empty())
    };
    let mut text = format!(
        "<now>\nTime: {}\nAnarchy: {}\nTheme: {}\nApp in front: {}\nYou think with: {}\nHome folder: {}\nThe guide \"desktop\": {anarchy}/default/agents/skills/anarchy/SKILL.md\nThe user's manual: {anarchy}/manual\n</now>\n",
        first_line("date", &["+%A %-d %B %Y, %H:%M"]),
        first_line("anarchy-version", &[]),
        first_line("anarchy-theme-current", &[]),
        front.as_deref().unwrap_or("none"),
        agent.name,
        hub.home.display(),
    );
    if !minds::memory_enabled(&hub.home) {
        text += "<memory>\nMemory is off, so you have no tool to remember with. When asked to remember something for later, say that your memory is off and that the user can turn it on in Settings, under Jill.\n</memory>\n";
    }
    if is_job {
        text += "<scheduled-job>\nThis is a scheduled job running on its own. Looking and answering are allowed. Anything that would ask the user will not run and will wait for them instead. Keep your final answer to one short line.\n</scheduled-job>\n";
    }
    if !story.is_empty() {
        text += &format!("<earlier-in-this-conversation>\n{story}</earlier-in-this-conversation>\n");
    }
    if !is_job && let Some(undone) = hub.undone() {
        text += &format!("{undone}\n");
    }
    let facts = hub.facts(request);
    if !facts.is_empty() {
        text += "<you-remember>\n";
        for fact in facts {
            text += &format!("{}. ({}) {}\n", fact.id, fact.kind, fact.text);
        }
        text += "</you-remember>\n";
    }
    text + "\n" + request
}

fn peer_cgroup(stream: &UnixStream) -> Option<String> {
    let mut peer = libc::ucred { pid: 0, uid: 0, gid: 0 };
    let mut size = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: the buffer is a ucred of the size given.
    let got = unsafe {
        libc::getsockopt(stream.as_raw_fd(), libc::SOL_SOCKET, libc::SO_PEERCRED, (&raw mut peer).cast(), &mut size)
    };
    if got != 0 || peer.pid <= 0 {
        return None;
    }
    std::fs::read_to_string(format!("/proc/{}/cgroup", peer.pid)).ok()
}

/// Whether the other end is the desktop's shell. Only it may answer
/// questions, undo and delete, so nothing an agent starts can say yes.
fn is_shell(stream: &UnixStream) -> bool {
    if cfg!(debug_assertions) && std::env::var_os("JILL_TEST_ANSWERS").is_some() {
        return true;
    }
    let mut peer = libc::ucred { pid: 0, uid: 0, gid: 0 };
    let mut size = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: the buffer is a ucred of the size given.
    let got = unsafe {
        libc::getsockopt(stream.as_raw_fd(), libc::SOL_SOCKET, libc::SO_PEERCRED, (&raw mut peer).cast(), &mut size)
    };
    // What Jill herself started stays in this service's group, however it
    // detaches, so a second shell of her own is not the desktop's.
    let group = |pid: &str| std::fs::read_to_string(format!("/proc/{pid}/cgroup")).unwrap_or_default();
    got == 0
        && group("self") != group(&peer.pid.to_string())
        && std::fs::read_link(format!("/proc/{}/exe", peer.pid))
            .is_ok_and(|exe| [Path::new("/usr/bin/quickshell"), Path::new("/usr/bin/qs")].contains(&exe.as_path()))
}

fn read_line(from: &mut impl BufRead) -> Option<Value> {
    read_message(from, LINE)
}

fn read_message(from: &mut impl BufRead, limit: u64) -> Option<Value> {
    let mut line = String::new();
    match from.by_ref().take(limit).read_line(&mut line) {
        Ok(n) if n > 0 => Some(serde_json::from_str(&line).unwrap_or(Value::Null)),
        _ => None,
    }
}

/// Whether the other end is a `jill` CLI outside the daemon's own service group.
fn is_jill_cli(stream: &UnixStream) -> bool {
    let mut peer = libc::ucred { pid: 0, uid: 0, gid: 0 };
    let mut size = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    // SAFETY: the buffer is a ucred of the size given.
    let got = unsafe {
        libc::getsockopt(stream.as_raw_fd(), libc::SOL_SOCKET, libc::SO_PEERCRED, (&raw mut peer).cast(), &mut size)
    };
    let group = |pid: &str| std::fs::read_to_string(format!("/proc/{pid}/cgroup")).unwrap_or_default();
    let Ok(me) = std::env::current_exe() else { return false };
    got == 0
        && peer.pid > 0
        && group("self") != group(&peer.pid.to_string())
        && std::fs::read_link(format!("/proc/{}/exe", peer.pid)).is_ok_and(|exe| exe == me)
}

fn serve(hub: &Arc<Hub>, ear: &Arc<Ear>, stream: UnixStream, token: &str, server: &Value) {
    let Ok(out) = stream.try_clone() else { return };
    let shell = is_shell(&stream);
    let cli = is_jill_cli(&stream);
    let mut lines = BufReader::new(stream);
    let mut joined = None;
    let reply_json = |mut out: &UnixStream, res: Result<Value>| {
        let body = match res {
            Ok(mut v) => {
                v["ok"] = true.into();
                v
            }
            Err(e) => json!({"ok": false, "error": format!("{e:#}")}),
        };
        let _ = writeln!(out, "{body}");
    };
    while let Some(message) = read_line(&mut lines) {
        let text = |key: &str| message[key].as_str().unwrap_or_default().trim().to_owned();
        match message["type"].as_str() {
            Some("tools") if message["token"] == token => {
                let in_job = hub.in_job();
                let list = tools::list(message["own"] == true && !in_job, &hub.home, in_job);
                let _ = writeln!(&out, "{}", json!({"tools": list}));
            }
            Some("tool") if message["token"] == token => {
                let answer = tools::call(hub, &text("name"), &message["arguments"]);
                let (said, image, failed) = match answer {
                    Ok((said, image)) => (said, image, false),
                    Err(e) => (format!("{e:#}"), None, true),
                };
                let mut content = vec![json!({"type": "text", "text": said})];
                if let Some(data) = image {
                    content.push(json!({"type": "image", "mimeType": "image/jpeg", "data": data}));
                }
                let _ = writeln!(&out, "{}", json!({"content": content, "isError": failed}));
            }
            Some("watch") if joined.is_none() => {
                joined = out.try_clone().ok().map(|out| hub.join(out, shell));
                if shell {
                    // Known before its list opens, or the list would fill in while it does.
                    hub.tell_card(&minds::offers(hub));
                }
            }
            Some("ask") if !text("text").is_empty() => hub.ask(text("text"), false),
            Some("job") => {
                let cgroup = peer_cgroup(&out).unwrap_or_default();
                let answer = match hub.start_job(&text("id"), &cgroup) {
                    Ok(()) => json!({"ok": true}),
                    Err(e) => json!({"ok": false, "error": format!("{e:#}")}),
                };
                let _ = writeln!(&out, "{answer}");
            }
            Some("take-job") if shell => {
                if let Err(e) = hub.take_job(&text("id")) {
                    hub.trouble(&format!("{e:#}"));
                }
            }
            Some("card") if shell => {
                if let Some(id) = joined {
                    hub.card_open(id, message["open"] == true);
                }
            }
            Some("areas") if shell => hub.has_areas(message["layers"].clone()),
            Some("stop") => hub.stop(),
            Some("answer") if shell => hub.answer(message["id"].as_u64().unwrap_or(0), &text("choice")),
            Some("key") if shell => match message["key"].as_str() {
                Some("down") => ear.key(hub, Key::Down),
                Some("up") => ear.key(hub, Key::Up),
                Some("tap") => ear.key(hub, Key::Tap),
                Some("name") => ear.key(hub, Key::Name),
                _ => {
                    ear.close();
                    hub.hush();
                }
            },
            Some("undo") if shell => hub.undo_from_card(),
            Some("new") if shell => hub.fresh(),
            Some("chats") if shell => match hub.chats() {
                Ok(chats) => hub.tell_card(&chats),
                Err(e) => eprintln!("jill: couldn't read the history: {e:#}"),
            },
            Some("open") if shell => {
                if let Err(e) = hub.open_chat(message["id"].as_i64().unwrap_or_default()) {
                    eprintln!("jill: {e:#}");
                }
            }
            Some("minds") if shell => {
                let (hub, server) = (hub.clone(), server.clone());
                std::thread::spawn(move || minds::look(&hub, &server));
            }
            Some("think") if shell => {
                if let Some(agent) = minds::agent(&text("agent")).filter(|a| a.installed()) {
                    let (model, effort) = (message["model"].as_str(), message["effort"].as_str());
                    if let Err(e) = minds::choose(&hub.home, agent, model, effort) {
                        eprintln!("jill: couldn't save the choice: {e:#}");
                    }
                    let mind = minds::model_name(&hub.root, agent, model.unwrap_or_default());
                    hub.change_mind(agent.id, &mind, &minds::chosen_effort(&hub.home, agent));
                    hub.tell_card(&minds::offers(hub));
                }
            }
            Some("forget") if shell => {
                if let Err(e) = hub.forget(message["id"].as_i64().unwrap_or(0)) {
                    eprintln!("jill: {e:#}");
                }
            }
            Some("memory-list") if shell || cli => reply_json(
                &out,
                hub.memory_entries().map(
                    |entries| json!({"memories": entries.iter().map(store::MemoryEntry::to_json).collect::<Vec<_>>()}),
                ),
            ),
            Some("memory-delete") if shell || cli => {
                let ids: Option<Vec<i64>> = message["ids"]
                    .as_array()
                    .and_then(|arr| arr.iter().map(|v| v.as_i64().filter(|n| *n > 0)).collect());
                let res = match ids {
                    Some(ids) if !ids.is_empty() => hub.forget_many(&ids).map(|()| json!({"deleted": ids})),
                    _ => Err(anyhow::anyhow!("Give at least one valid memory number to delete.")),
                };
                reply_json(&out, res);
            }
            Some("memory-clear") if shell || cli => {
                reply_json(&out, hub.clear_memory().map(|cleared| json!({"cleared": cleared})));
            }
            Some("memory-export") if shell || cli => {
                let file = text("file");
                let res = if file.is_empty() {
                    Err(anyhow::anyhow!("Give a file path to export to."))
                } else {
                    hub.export_memory(Path::new(&file)).map(|count| json!({"file": file, "count": count}))
                };
                reply_json(&out, res);
            }
            Some("history-clear") if shell || cli => {
                reply_json(&out, hub.clear_history().map(|()| json!({})));
            }
            Some("jobs-list") if shell || cli => {
                reply_json(
                    &out,
                    hub.list_jobs().map(|jobs| json!({"jobs": jobs.iter().map(Job::to_json).collect::<Vec<_>>()})),
                );
            }
            Some("job-pause") if shell || cli => {
                let id = text("id");
                reply_json(&out, hub.pause_job(&id, true).map(|()| json!({"id": id, "paused": true})));
            }
            Some("job-resume") if shell || cli => {
                let id = text("id");
                reply_json(&out, hub.pause_job(&id, false).map(|()| json!({"id": id, "paused": false})));
            }
            Some("job-delete") if shell || cli => {
                let id = text("id");
                reply_json(&out, hub.cancel_job(&id).map(|_| json!({"id": id})));
            }
            Some(
                "memory-list" | "memory-delete" | "memory-clear" | "memory-export" | "history-clear" | "jobs-list"
                | "job-pause" | "job-resume" | "job-delete",
            ) => reply_json(&out, Err(anyhow::anyhow!("Only the user may do that."))),
            _ => {}
        }
    }
    if let Some(id) = joined {
        // Nobody would see that she listens.
        if shell {
            ear.close();
            hub.hush();
        }
        hub.leave(id);
    }
}

// The tools server an agent starts

fn mcp() -> Result<()> {
    let socket = std::env::var_os("JILL_SOCKET").context("only Jill's agent starts this")?;
    let token = std::env::var("JILL_TOKEN").context("only Jill's agent starts this")?;
    let out = Arc::new(Mutex::new(std::io::stdout()));
    let mut lines = std::io::stdin().lock();
    while let Some(message) = read_line(&mut lines) {
        let (Some(method), Some(id)) = (message["method"].as_str(), message.get("id").cloned()) else { continue };
        let reply = move |out: &Mutex<std::io::Stdout>, result: Value| {
            let mut out = out.lock().unwrap_or_else(|b| b.into_inner());
            let _ = writeln!(out, "{}", json!({"jsonrpc": "2.0", "id": id, "result": result}));
            let _ = out.flush();
        };
        match method {
            "initialize" => reply(
                &out,
                json!({"protocolVersion": message["params"]["protocolVersion"].as_str().unwrap_or("2025-06-18"), "capabilities": {"tools": {}}, "serverInfo": {"name": "jill", "version": env!("CARGO_PKG_VERSION")}}),
            ),
            "tools/list" | "tools/call" => {
                // On its own thread: a question may take the user minutes.
                let (out, socket, token) = (out.clone(), socket.clone(), token.clone());
                let list = method == "tools/list";
                std::thread::spawn(move || {
                    let params = &message["params"];
                    let request = if list {
                        json!({"type": "tools", "token": token, "own": std::env::var_os("JILL_OWN").is_some()})
                    } else {
                        json!({"type": "tool", "token": token, "name": params["name"], "arguments": params["arguments"]})
                    };
                    let answer = (|| {
                        let stream = UnixStream::connect(&socket).ok()?;
                        writeln!(&stream, "{request}").ok()?;
                        // A picture can be larger than anything a client may send.
                        read_message(&mut BufReader::new(stream), 32 << 20)
                    })()
                    .unwrap_or_else(|| {
                        if list {
                            json!({"tools": []})
                        } else {
                            json!({"content": [{"type": "text", "text": "Jill's helper is gone, so this did not finish."}], "isError": true})
                        }
                    });
                    reply(&out, answer);
                });
            }
            _ => reply(&out, json!({})),
        }
    }
    Ok(())
}

// The terminal

fn ask(request: &str) -> Result<()> {
    let stream = UnixStream::connect(socket_path()?).context("Jill isn't running. Turn her on first")?;
    let mut lines = BufReader::new(stream.try_clone()?);
    writeln!(&stream, "{}", json!({"type": "watch"}))?;
    read_line(&mut lines);
    writeln!(&stream, "{}", json!({"type": "ask", "text": request}))?;
    let (mut steps, mut question) = (0, 0);
    let mut ours = false;
    while let Some(view) = read_line(&mut lines) {
        ours |= view["mood"] == "working" && view["asked"] == request;
        if !ours {
            continue;
        }
        let all = view["steps"].as_array().map(Vec::as_slice).unwrap_or_default();
        while let Some(step) = all.get(steps).filter(|s| s["state"] != "running") {
            let mark = if step["state"] == "done" { "✓" } else { "✗" };
            eprintln!("{mark} {}", step["why"].as_str().unwrap_or_default());
            steps += 1;
        }
        if let Some(id) = view["question"]["id"].as_u64().filter(|id| *id != question) {
            question = id;
            eprintln!("? {} Answer on Jill's card.", view["question"]["title"].as_str().unwrap_or_default());
        }
        let mood = view["mood"].as_str().unwrap_or_default();
        if matches!(mood, "done" | "stopped" | "trouble") {
            println!("{}", view["said"].as_str().unwrap_or_default());
            if let Some(note) = view["note"].as_str().filter(|n| !n.is_empty()) {
                eprintln!("{note}");
            }
            if mood == "trouble" {
                std::process::exit(1);
            }
            return Ok(());
        }
    }
    bail!("Jill's helper went away")
}

fn run_job(id: &str) -> Result<()> {
    if !jobs::valid_id(id) {
        bail!("Invalid job id");
    }
    let stream = UnixStream::connect(socket_path()?).context("Jill isn't running")?;
    let mut lines = BufReader::new(stream.try_clone()?);
    writeln!(&stream, "{}", json!({"type": "job", "id": id}))?;
    let answer = read_line(&mut lines).context("Jill's helper went away")?;
    if answer["ok"] == true {
        Ok(())
    } else {
        bail!("{}", answer["error"].as_str().unwrap_or("The job could not be started"))
    }
}

// Settings CLI (prints one JSON value to stdout, errors to stderr with exit 1)

fn home_dir() -> Result<PathBuf> {
    Ok(PathBuf::from(std::env::var_os("HOME").context("HOME is not set")?).canonicalize()?)
}

fn path_size(path: &Path) -> u64 {
    let Ok(meta) = std::fs::symlink_metadata(path) else { return 0 };
    if meta.is_file() {
        return meta.len();
    }
    if meta.is_dir() {
        return std::fs::read_dir(path).into_iter().flatten().flatten().map(|e| path_size(&e.path())).sum();
    }
    0
}

fn db_size(path: &Path) -> u64 {
    let mut total = path_size(path);
    if let Some(name) = path.file_name().and_then(|n| n.to_str()) {
        for suffix in ["-wal", "-shm", "-journal"] {
            total += path_size(&path.with_file_name(format!("{name}{suffix}")));
        }
    }
    total
}

/// Sends a Settings request to the running daemon. Returns `Ok(None)` when no daemon is running.
fn via_daemon(message: Value) -> Result<Option<Value>> {
    let Ok(path) = socket_path() else { return Ok(None) };
    let stream = match UnixStream::connect(&path) {
        Ok(s) => s,
        Err(e) if matches!(e.kind(), std::io::ErrorKind::NotFound | std::io::ErrorKind::ConnectionRefused) => {
            return Ok(None);
        }
        Err(e) => return Err(e.into()),
    };
    stream.set_write_timeout(Some(Duration::from_secs(5)))?;
    stream.set_read_timeout(Some(Duration::from_secs(30)))?;
    writeln!(&stream, "{message}")?;
    let reply = read_line(&mut BufReader::new(stream)).context("Jill's helper did not answer")?;
    if reply["ok"] == true {
        Ok(Some(reply))
    } else {
        bail!("{}", reply["error"].as_str().unwrap_or("The request failed"))
    }
}

fn read_memories(root: &Path) -> Result<Value> {
    if let Some(reply) = via_daemon(json!({"type": "memory-list"}))? {
        return Ok(reply["memories"].clone());
    }
    Ok(match store::Memory::open_existing(root)? {
        Some(memory) => json!(memory.entries()?.iter().map(store::MemoryEntry::to_json).collect::<Vec<_>>()),
        None => json!([]),
    })
}

fn read_jobs(root: &Path) -> Result<Value> {
    if let Some(reply) = via_daemon(json!({"type": "jobs-list"}))? {
        return Ok(reply["jobs"].clone());
    }
    Ok(match jobs::Schedules::open_existing(root)? {
        Some(schedules) => json!(schedules.list()?.iter().map(Job::to_json).collect::<Vec<_>>()),
        None => json!([]),
    })
}

fn cmd_settings() -> Result<()> {
    let home = home_dir()?;
    let root = data()?;
    let (active, agents) = minds::list_agents(&home);
    let memories = read_memories(&root)?;
    let jobs = read_jobs(&root)?;
    let bytes = json!({
        "memory": db_size(&root.join("memory.db")),
        "history": db_size(&root.join("history.db")),
        "undo": path_size(&root.join("undo")),
        "backups": path_size(&root.join("backups")),
        "voice": path_size(&root.join("voice")),
    });
    println!("{}", json!({"agent": active, "agents": agents, "memories": memories, "jobs": jobs, "bytes": bytes}));
    Ok(())
}

fn parse_memory_ids(args: &[String]) -> Result<Vec<i64>> {
    if args.is_empty() {
        bail!("Give at least one memory number to delete.");
    }
    args.iter()
        .map(|s| {
            if s.is_empty() || !s.bytes().all(|b| b.is_ascii_digit()) {
                bail!("Invalid memory id: {s}");
            }
            let id: i64 = s.parse().with_context(|| format!("Invalid memory id: {s}"))?;
            if id < 1 {
                bail!("Invalid memory id: {s}");
            }
            Ok(id)
        })
        .collect()
}

fn cmd_memory(args: &[String]) -> Result<()> {
    let root = data()?;
    match args.first().map(String::as_str) {
        Some("list") if args.len() == 1 => {
            println!("{}", read_memories(&root)?);
        }
        Some("delete") if args.len() > 1 => {
            let ids = parse_memory_ids(&args[1..])?;
            if let Some(reply) = via_daemon(json!({"type": "memory-delete", "ids": ids}))? {
                println!("{}", json!({"ok": true, "deleted": reply["deleted"]}));
            } else {
                let mut memory = store::Memory::open_existing(&root)?
                    .with_context(|| format!("There is no memory with the number {}.", ids[0]))?;
                memory.forget_many(&ids)?;
                println!("{}", json!({"ok": true, "deleted": ids}));
            }
        }
        Some("clear") if args.len() == 1 => {
            if let Some(reply) = via_daemon(json!({"type": "memory-clear"}))? {
                println!("{}", json!({"ok": true, "cleared": reply["cleared"]}));
            } else {
                let cleared = match store::Memory::open_existing(&root)? {
                    Some(mut memory) => memory.clear()?,
                    None => {
                        store::clear_backups(&root);
                        0
                    }
                };
                println!("{}", json!({"ok": true, "cleared": cleared}));
            }
        }
        Some("export") if args.len() == 2 => {
            let raw = PathBuf::from(&args[1]);
            if args[1].is_empty() {
                bail!("Give a file path to export to.");
            }
            let path = if raw.is_absolute() { raw } else { std::env::current_dir()?.join(raw) };
            let path_str = path.to_string_lossy().into_owned();
            if let Some(reply) = via_daemon(json!({"type": "memory-export", "file": path_str}))? {
                println!("{}", json!({"ok": true, "file": reply["file"], "count": reply["count"]}));
            } else {
                let count = match store::Memory::open_existing(&root)? {
                    Some(memory) => memory.export_markdown(&path)?,
                    None => {
                        store::write_markdown_export(&path, &[])?;
                        0
                    }
                };
                println!("{}", json!({"ok": true, "file": path_str, "count": count}));
            }
        }
        _ => bail!("Usage: jill memory list | delete <id>... | clear | export <file>"),
    }
    Ok(())
}

fn cmd_history_clear() -> Result<()> {
    if via_daemon(json!({"type": "history-clear"}))?.is_some() {
        println!("{}", json!({"ok": true}));
        return Ok(());
    }
    let root = data()?;
    if let Some(history) = store::History::open_existing(&root)? {
        history.clear()?;
    }
    undo::clear(&root.join("undo"))?;
    println!("{}", json!({"ok": true}));
    Ok(())
}

fn cmd_jobs(args: &[String]) -> Result<()> {
    let root = data()?;
    match args.first().map(String::as_str) {
        Some("list") if args.len() == 1 => {
            println!("{}", read_jobs(&root)?);
        }
        Some(verb @ ("pause" | "resume" | "delete")) if args.len() == 2 => {
            let id = &args[1];
            if !jobs::valid_id(id) {
                bail!("That is not a valid job id.");
            }
            let msg = format!("job-{verb}");
            if let Some(reply) = via_daemon(json!({"type": msg, "id": id}))? {
                println!("{reply}");
            } else {
                let home = home_dir()?;
                let schedules =
                    jobs::Schedules::open_existing(&root)?.context("There is no scheduled job with that id.")?;
                match verb {
                    "pause" => {
                        schedules.set_paused(id, true)?;
                        println!("{}", json!({"ok": true, "id": id, "paused": true}));
                    }
                    "resume" => {
                        schedules.set_paused(id, false)?;
                        println!("{}", json!({"ok": true, "id": id, "paused": false}));
                    }
                    _ => {
                        schedules.cancel(&home, id)?;
                        println!("{}", json!({"ok": true, "id": id}));
                    }
                }
            }
        }
        Some("missed") if args.len() == 1 => {
            let asked = jobs::Schedules::open_existing(&root)?.map_or(Ok(0), |s| s.ask_about_missed())?;
            println!("{}", json!({"asked": asked}));
        }
        _ => bail!("Usage: jill jobs list | missed | pause <id> | resume <id> | delete <id>"),
    }
    Ok(())
}
