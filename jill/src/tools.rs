//! What Jill can do. Each tool works out what it would touch, asks through the
//! hub if the rules say so, keeps what undoing needs, and only then acts.

use crate::hub::{Ask, Hub};
use crate::rules::{self, Level};
use crate::{hands, screen, undo};
use anyhow::{Context, Result, anyhow, bail};
use serde_json::{Value, json};
use std::fs::{self, File};
use std::io::{Read, Seek};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};
use std::sync::mpsc;
use std::time::Duration;

/// Longest output an agent is given back, from the start and the end.
const OUTPUT: usize = 24_000;
const LONGEST: u64 = 1800;

pub fn list(own: bool, home: &Path, job: bool) -> Value {
    let why = json!({"type": "string", "description": "What this step does, in a few words for the user, such as \"Find the biggest files\""});
    let tool = |name: &str, about: &str, fields: Value, required: &[&str]| {
        let mut properties = fields;
        properties["why"] = why.clone();
        json!({"name": name, "description": about, "inputSchema": {"type": "object", "properties": properties, "required": required.iter().chain(&["why"]).collect::<Vec<_>>()}})
    };
    let text = |about: &str| json!({"type": "string", "description": about});
    let mut all = json!([
        tool(
            "run_command",
            "Runs a command in bash, in the user's home folder, and returns its output. Commands that only look run at once; others wait for the user's yes. There is no terminal and no input, so it must not ask for anything. One plain command is best: the user reads it before allowing it.",
            json!({"command": text("The command"), "seconds": {"type": "integer", "description": "How long it may take, 120 unless given, 1800 at most"}}),
            &["command"]
        ),
        tool(
            "open",
            "Opens an app by its name, a web page by its address, or a file or folder by its path, in a window for the user.",
            json!({"what": text("An app's name, an https:// address, or a path")}),
            &["what"]
        ),
        tool(
            "write_file",
            "Writes a whole text file, new or in place of an old one. Can be undone.",
            json!({"path": text("Full path, or from ~/"), "content": text("The whole content")}),
            &["path", "content"]
        ),
        tool(
            "edit_file",
            "Replaces one piece of text in a file. The old text must be in it exactly once. Can be undone.",
            json!({"path": text("Full path, or from ~/"), "old": text("The exact text to replace"), "new": text("What to put there")}),
            &["path", "old", "new"]
        ),
        tool(
            "move_files",
            "Moves or renames files and folders, never replacing anything. Folders on the way are made. Can be undone.",
            json!({"files": {"type": "array", "maxItems": 500, "items": {"type": "object", "properties": {"from": text("Full path, or from ~/"), "to": text("Full new path, with its name")}, "required": ["from", "to"]}}}),
            &["files"]
        ),
        tool(
            "trash_files",
            "Moves files and folders to the Trash. Can be undone.",
            json!({"paths": {"type": "array", "maxItems": 500, "items": text("Full path, or from ~/")}}),
            &["paths"]
        ),
        tool(
            "undo_last_task",
            "Takes back what the last task that changed something did, as far as that is possible.",
            json!({}),
            &[]
        ),
        tool(
            "list_jobs",
            "Lists all scheduled jobs with their id, title, schedule, state, and last result.",
            json!({}),
            &[]
        ),
    ]);
    if crate::minds::memory_enabled(home) {
        all.as_array_mut().unwrap().push(tool(
            "remember",
            "Saves one lasting fact about the user, in one short sentence. What they did not ask to have saved is shown to them first.",
            json!({"kind": {"type": "string", "enum": crate::store::KINDS}, "fact": text("The fact"), "replaces": {"type": "integer", "description": "The number of a remembered fact this one replaces"}}),
            &["kind", "fact"]
        ));
        all.as_array_mut().unwrap().push(tool(
            "recall",
            "Searches what was remembered about the user.",
            json!({"about": text("Words to look for, or empty for everything")}),
            &["about"],
        ));
    }
    if !job {
        all.as_array_mut().unwrap().push(tool(
            "schedule_job",
            "Schedules a request to run later on a systemd user timer. Always asks the user first, showing the title, when it runs, and the full request. A scheduled run only looks and answers; anything that would ask the user waits instead.",
            json!({
                "title": text("Short name for this job"),
                "when": text("A systemd OnCalendar expression (such as \"daily\" or \"Mon *-*-* 09:00:00\") or a one-off local time (such as \"2026-12-30 14:30\")"),
                "request": text("The full request to run when it is due"),
            }),
            &["title", "when", "request"],
        ));
        all.as_array_mut().unwrap().push(tool(
            "cancel_job",
            "Cancels and removes a scheduled job by its id.",
            json!({"id": text("The job's id from list_jobs")}),
            &["id"],
        ));
    }
    let (screen, hands) = crate::minds::screen_tools(home);
    if !job && screen {
        all.as_array_mut().unwrap().push(tool(
            "look_at_screen",
            "Looks once at the window in front (the default) or the focused screen, where your own card may be in the way. Returns the app, title and words with their positions. Only use it when the request needs it.",
            json!({"what": {"type": "string", "enum": ["window", "screen"], "default": "window"}}),
            &[],
        ));
    }
    if !job && hands {
        all.as_array_mut().unwrap().push(tool(
            "use_mouse_and_keyboard",
            "One action in an app. Use logical screen coordinates from look_at_screen. Move, click, scroll and drag start at x,y. Drag ends at to_x,to_y in the same window. Your own card is never in the way of it. Type text or press one key combination in the focused window. Set sends to true for a click that sends, pays, buys, posts or deletes. Cannot be undone.",
            json!({
                "action": {"type": "string", "enum": ["move", "click", "drag", "scroll", "type", "press"]},
                "x": {"type": "integer"}, "y": {"type": "integer"},
                "to_x": {"type": "integer"}, "to_y": {"type": "integer"},
                "button": {"type": "string", "enum": ["left", "right", "middle"], "default": "left"},
                "count": {"type": "integer", "enum": [1, 2], "default": 1},
                "sends": {"type": "boolean", "description": "Set true when sending, paying, buying, posting or deleting"},
                "steps": {"type": "integer", "description": "Wheel steps, positive down, negative up"},
                "text": text("The whole text to type"),
                "key": text("One key, optionally with Ctrl, Alt or Shift, such as Ctrl+A or Shift+Return"),
            }),
            &["action"],
        ));
    }
    if !job && own {
        // Only for an agent that asks before each use of its own.
        all.as_array_mut().unwrap().push(tool(
            "use_own_file_tool",
            "Asks the user to open your own built-in file tool for this one request. Only for what write_file and edit_file cannot do, such as a notebook. It is shut again when the request ends.",
            json!({"reason": text("What you need it for, in one short sentence")}),
            &["reason"],
        ));
    }
    all
}

fn text<'a>(args: &'a Value, key: &str) -> Result<&'a str> {
    args[key].as_str().with_context(|| format!("\"{key}\" is missing"))
}

/// Runs one tool. An `Err` is told to the agent as a failure.
pub fn call(hub: &Hub, name: &str, args: &Value) -> Result<(String, Option<String>)> {
    let why = one_line(args["why"].as_str().unwrap_or_default(), 90);
    let in_job = hub.in_job();
    let said = match name {
        "look_at_screen" if in_job => bail!("Scheduled jobs never look at the screen."),
        "look_at_screen" => return screen::look(hub, args),
        "use_mouse_and_keyboard" if in_job => bail!("Scheduled jobs never use the mouse or keyboard."),
        "use_mouse_and_keyboard" => hands::act(hub, args),
        "run_command" => {
            run_command(hub, &why, text(args, "command")?, args["seconds"].as_u64().unwrap_or(120).clamp(1, LONGEST))
        }
        "open" => open(hub, &why, text(args, "what")?),
        "write_file" => {
            let content = text(args, "content")?.to_owned();
            change_file(hub, &why, text(args, "path")?, |_| Ok(content))
        }
        "edit_file" => {
            let (old, new) = (text(args, "old")?.to_owned(), text(args, "new")?.to_owned());
            change_file(hub, &why, text(args, "path")?, move |before| {
                let before = before.context("There is no such file")?;
                match before.matches(&old).count() {
                    1 if !old.is_empty() => Ok(before.replacen(&old, &new, 1)),
                    0 => bail!("The old text is not in the file"),
                    n => bail!("The old text is in the file {n} times; give more of what is around it"),
                }
            })
        }
        "move_files" => move_files(hub, &why, args),
        "trash_files" => trash_files(hub, &why, args),
        "undo_last_task" => undo_last(hub, &why),
        "remember" if !crate::minds::memory_enabled(&hub.home) => bail!("Memory is turned off in Settings."),
        "remember" => remember(hub, &why, args),
        "recall" if !crate::minds::memory_enabled(&hub.home) => bail!("Memory is turned off in Settings."),
        "recall" => recall(hub, args),
        "schedule_job" if in_job => bail!("Scheduled jobs cannot schedule other jobs."),
        "schedule_job" => schedule_job(hub, &why, args),
        "list_jobs" => list_jobs(hub),
        "cancel_job" if in_job => bail!("Scheduled jobs cannot cancel jobs."),
        "cancel_job" => cancel_job(hub, &why, text(args, "id")?),
        "use_own_file_tool" if in_job => bail!("Scheduled jobs cannot open your own file tool."),
        "use_own_file_tool" => use_own(hub, &why, text(args, "reason")?),
        _ => bail!("There is no tool called {name}"),
    }?;
    Ok((said, None))
}

fn use_own(hub: &Hub, why: &str, reason: &str) -> Result<String> {
    let agent = hub.agent().filter(|a| !a.own.is_empty()).context("You have no tool of your own that can be opened")?;
    if hub.own_open() {
        return Ok(format!("It is open already. Use {} now.", agent.own));
    }
    let title = format!("Let {} use its own file tool?", agent.name);
    let step = hub.permit(Ask {
        level: Level::Each(
            "It can then change files by itself until this request ends. Jill may not be able to undo it.",
        ),
        title: &title,
        why,
        what: &format!("{}\n{}", agent.own, shown(&one_line(reason, 200))),
        note: "",
    })?;
    hub.open_own();
    step.done(format!(
        "The user opened it for this request only. Use {} now, on full paths; it works although you were told it is shut. Each change is shown to the user.",
        agent.own
    ))
}

/// Text on one line, cut to a length.
pub fn one_line(text: &str, most: usize) -> String {
    let flat = text.split_whitespace().collect::<Vec<_>>().join(" ");
    if flat.chars().count() <= most { flat } else { flat.chars().take(most - 1).chain(['…']).collect() }
}

/// Characters that would let a command look different from what it is, such as
/// ones that reverse the text, are shown by their numbers.
pub fn shown(text: &str) -> String {
    text.chars()
        .map(|c| match c {
            '\n' => "\n".into(),
            c if c.is_control() || matches!(c, '\u{200b}'..='\u{200f}' | '\u{2028}'..='\u{202e}' | '\u{2060}'..='\u{206f}' | '\u{feff}') => format!("\\u{{{:x}}}", c as u32),
            c => c.to_string(),
        })
        .collect()
}

fn clip(mut text: String) -> String {
    if text.len() > OUTPUT {
        let (mut a, mut b) = (OUTPUT * 2 / 3, text.len() - OUTPUT / 3);
        while !text.is_char_boundary(a) {
            a -= 1;
        }
        while !text.is_char_boundary(b) {
            b += 1;
        }
        text = format!("{}\n[… {} characters left out …]\n{}", &text[..a], b - a, &text[b..]);
    }
    text
}

/// Runs a program in its own group, so stopping reaches everything it started.
pub fn execute(hub: &Hub, command: &mut Command, seconds: u64) -> Result<Output> {
    if hub.stopped() {
        bail!("The user stopped it");
    }
    command.process_group(0);
    for name in ["JILL_TOKEN", "JILL_SOCKET", "LISTEN_FDS", "LISTEN_PID", "NOTIFY_SOCKET"] {
        command.env_remove(name);
    }
    let child = command.spawn()?;
    let group = child.id() as i32;
    let _running = hub.running(group);
    let (tell, told) = mpsc::channel();
    std::thread::spawn(move || tell.send(child.wait_with_output()));
    let ended = match told.recv_timeout(Duration::from_secs(seconds)) {
        Ok(output) => output?,
        Err(_) => {
            stop_group(group);
            bail!("It was still running after {seconds} seconds, so it was stopped");
        }
    };
    if hub.stopped() {
        bail!("The user stopped it");
    }
    Ok(ended)
}

fn run(hub: &Hub, mut command: Command, seconds: u64) -> Result<(Option<i32>, String)> {
    let mut out: File = unnamed_file()?;
    command.stdin(Stdio::null()).stdout(out.try_clone()?).stderr(out.try_clone()?);
    let ended = execute(hub, &mut command, seconds)?.status.code();
    let mut text = vec![];
    out.rewind()?;
    out.take(8 << 20).read_to_end(&mut text)?;
    Ok((ended, clip(String::from_utf8_lossy(&text).into_owned())))
}

pub fn stop_group(group: i32) {
    // SAFETY: only sends a signal; the group is one this process started.
    unsafe {
        libc::kill(-group, libc::SIGTERM);
    }
    std::thread::spawn(move || {
        std::thread::sleep(Duration::from_secs(2));
        // SAFETY: as above.
        unsafe { libc::kill(-group, libc::SIGKILL) };
    });
}

pub fn unnamed_file() -> Result<File> {
    use std::os::fd::FromRawFd;
    // SAFETY: the name is a valid C string and the result is checked.
    let fd = unsafe { libc::memfd_create(c"jill-output".as_ptr(), libc::MFD_CLOEXEC) };
    if fd < 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    // SAFETY: the descriptor was just made and is owned by nothing else.
    Ok(unsafe { File::from_raw_fd(fd) })
}

fn settings_files(home: &Path) -> Vec<(PathBuf, Vec<u8>)> {
    let dir = home.join(".config/anarchy");
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| e.metadata().is_ok_and(|m| m.is_file() && m.len() < 1 << 20))
        .filter_map(|e| Some((e.path(), fs::read(e.path()).ok()?)))
        .collect()
}

fn run_command(hub: &Hub, why: &str, text: &str, seconds: u64) -> Result<String> {
    let level = rules::command(text);
    let undoable = level == Level::Free;
    let step = hub.permit(Ask {
        level,
        title: "Run this command?",
        why,
        what: &shown(text),
        note: if undoable { "" } else { "Jill can't undo what a command does." },
    })?;
    let mut command = Command::new("bash");
    command.args(["-c", text]).current_dir(&hub.home);

    // Anarchy's own settings can be put back, whichever command set them.
    let ours = text.trim_start().starts_with("anarchy");
    let before = if ours { settings_files(&hub.home) } else { vec![] };
    let look = |name: &str, args: &[&str]| {
        Command::new(name)
            .args(args)
            .output()
            .ok()
            .filter(|o| o.status.success())
            .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned())
    };
    let setting = [("theme", "--folder"), ("font", ""), ("icons", "")]
        .into_iter()
        .find(|(name, _)| ours && text.replace('-', " ").contains(&format!("{name} set")))
        .and_then(|(name, arg)| {
            Some((name, look(&format!("anarchy-{name}-current"), &[arg][..usize::from(!arg.is_empty())])?))
        });

    let ran = run(hub, command, seconds);
    hub.with_undo(|undo| {
        if let Some((name, old)) = &setting {
            undo.setting(&[&format!("anarchy-{name}-set"), old])?;
        }
        for (path, old) in &before {
            if fs::read(path).is_ok_and(|new| new != *old) {
                undo.changed_from(path, old)?;
            }
        }
        if !undoable {
            undo.beyond(&one_line(&shown(text), 120))?;
        }
        Ok(())
    })?;
    match ran {
        Ok((Some(0), output)) => {
            step.done(if output.trim().is_empty() { "It worked, and printed nothing.".into() } else { output })
        }
        Ok((code, output)) => step.failed(anyhow!(
            "It failed ({}).\n{output}",
            code.map_or("stopped by a signal".into(), |c| format!("exit {c}"))
        )),
        Err(e) => step.failed(e),
    }
}

/// Finds an installed app by what the user would call it.
fn find_app(name: &str, home: &Path) -> Option<(String, String)> {
    let wanted = name.to_lowercase();
    let mut dirs = vec![home.join(".local/share")];
    dirs.extend(
        std::env::var("XDG_DATA_DIRS")
            .unwrap_or_else(|_| "/usr/local/share:/usr/share".into())
            .split(':')
            .map(PathBuf::from),
    );
    let mut best: Option<(u8, String, String)> = None;
    for dir in dirs {
        for file in fs::read_dir(dir.join("applications")).into_iter().flatten().flatten() {
            let id = file.file_name().to_string_lossy().into_owned();
            let Some(stem) = id.strip_suffix(".desktop") else { continue };
            let Ok(entry) = fs::read_to_string(file.path()) else { continue };
            let main = entry.split("\n[").next().unwrap_or_default();
            let field =
                |key: &str| main.lines().find_map(|l| l.strip_prefix(key)?.strip_prefix('=')).unwrap_or_default();
            if field("NoDisplay") == "true" || field("Hidden") == "true" {
                continue;
            }
            let title = field("Name").to_owned();
            let low = title.to_lowercase();
            let rank = if low == wanted || stem.to_lowercase() == wanted {
                0
            } else if low.split_whitespace().any(|w| w == wanted) {
                1
            } else if low.starts_with(&wanted) || field("GenericName").to_lowercase() == wanted {
                2
            } else {
                continue;
            };
            if best.as_ref().is_none_or(|b| rank < b.0) {
                best = Some((rank, id, title));
            }
        }
    }
    best.map(|b| (b.1, b.2))
}

/// Files that would run something when opened.
fn runs(path: &Path) -> bool {
    use std::os::unix::fs::PermissionsExt;
    let kind = path.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    [
        "desktop",
        "sh",
        "appimage",
        "run",
        "exe",
        "msi",
        "bat",
        "jar",
        "flatpakref",
        "flatpak",
        "rpm",
        "deb",
        "py",
        "html",
        "htm",
        "xhtml",
        "svg",
    ]
    .contains(&kind.as_str())
        || fs::metadata(path).is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
}

fn open(hub: &Hub, why: &str, what: &str) -> Result<String> {
    let mut command = Command::new("uwsm-app");
    command.arg("--");
    let (level, shows, said);
    if what.starts_with("https://") || what.starts_with("http://") {
        if what.chars().any(|c| c.is_whitespace() || c.is_control()) {
            bail!("That is not a web address");
        }
        command = Command::new("anarchy-launch-browser");
        command.arg(what);
        // A long address can carry data away to whoever it belongs to.
        let long = what.len() > 200 || what.split_once('?').is_some_and(|(_, q)| q.len() > 80);
        level = if long {
            Level::Each("A long address like this can carry data to another computer.")
        } else {
            Level::Free
        };
        (shows, said) = (what.to_owned(), "The page is open.".to_owned());
    } else if what.starts_with('/') || what.starts_with('~') {
        let path = rules::real_path(what, &hub.home).context("That path can't be used")?;
        if !path.exists() {
            bail!("There is nothing at {}", path.display());
        }
        level = match rules::change(&path) {
            Level::Never(why) => Level::Never(why),
            Level::Each(why) if rules::private_path(&path) => Level::Each(why),
            _ if runs(&path) => Level::Each("Opening this may run it."),
            _ => Level::Free,
        };
        command.arg("xdg-open").arg(&path);
        (shows, said) = (path.display().to_string(), "It is open.".to_owned());
    } else {
        let (id, title) =
            find_app(what, &hub.home).with_context(|| format!("No app called \"{what}\" is installed"))?;
        command.arg(&id);
        level = Level::Free;
        (shows, said) = (title.clone(), format!("{title} is opening."));
    }
    let step = hub.permit(Ask { level, title: "Open this?", why, what: &shown(&shows), note: "" })?;
    command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).process_group(0);
    let mut child = match command.spawn() {
        Ok(child) => child,
        Err(e) => return step.failed(e.into()),
    };
    // The launcher hands the app over and ends; an app that fails, ends early.
    let (tell, told) = mpsc::channel();
    std::thread::spawn(move || tell.send(child.wait()));
    match told.recv_timeout(Duration::from_millis(1500)) {
        Ok(Ok(status)) if !status.success() => step.failed(anyhow!("It didn't open")),
        _ => step.done(said),
    }
}

/// The lines that differ, for the question.
fn difference(old: Option<&str>, new: &str) -> String {
    let Some(old) = old else {
        return format!("New file:\n{new}");
    };
    let (a, b): (Vec<&str>, Vec<&str>) = (old.lines().collect(), new.lines().collect());
    let start = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    let end = a[start..].iter().rev().zip(b[start..].iter().rev()).take_while(|(x, y)| x == y).count();
    let lines = |mark: char, lines: &[&str]| lines.iter().map(|l| format!("{mark} {l}\n")).collect::<String>();
    format!("{}{}", lines('-', &a[start..a.len() - end]), lines('+', &b[start..b.len() - end]))
}

fn change_file(hub: &Hub, why: &str, path: &str, new: impl FnOnce(Option<&str>) -> Result<String>) -> Result<String> {
    let path = rules::real_path(path, &hub.home).context("Give a full path, or one from ~/, without \"..\"")?;
    let old = match fs::read(&path) {
        Ok(bytes) => Some(String::from_utf8(bytes).ok().context("That file is not text")?),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => None,
        Err(e) => return Err(e.into()),
    };
    let new = new(old.as_deref())?;
    if old.as_deref() == Some(&new) {
        return Ok("The file already says that; nothing changed.".into());
    }
    let what = format!("{}\n{}", path.display(), difference(old.as_deref(), &new).trim_end());
    let undoable = old.as_ref().is_none_or(|o| o.len() as u64 <= undo::FILE_LIMIT);
    let ask = Ask {
        level: rules::change(&path),
        title: if old.is_some() { "Change this file?" } else { "Make this file?" },
        why,
        what: &shown(&what),
        note: "",
    };
    let step = if undoable { hub.permit_undoable(ask)? } else { hub.permit(ask)? };
    let result = (|| {
        if fs::read(&path).ok() != old.map(String::into_bytes) {
            bail!("The file changed while I was asking; read it again");
        }
        if let Some(folder) = path.parent() {
            fs::create_dir_all(folder)?;
        }
        hub.with_undo(|undo| {
            let kept = undo.keep(&path)?;
            undo::write_whole(&path, new.as_bytes())?;
            match kept {
                Some(kept) => undo.changed(&path, kept),
                None => undo.beyond(&format!("{} was too large to keep a copy of", path.display())),
            }
        })
    })();
    match result {
        Ok(()) => step.done(format!("Saved {}.", path.display())),
        Err(e) => step.failed(e),
    }
}

fn worst(levels: impl Iterator<Item = Level>) -> Level {
    let rank = |l: &Level| match l {
        Level::Free => 0,
        Level::Major => 1,
        Level::Each(_) => 2,
        Level::Admin => 3,
        Level::Never(_) => 4,
    };
    levels.max_by_key(rank).unwrap_or(Level::Major)
}

/// The user's home, what holds it, and the folders everything else lives in.
fn too_big(path: &Path, home: &Path) -> bool {
    home.starts_with(path)
        || [".config", ".local", ".local/share", ".local/state", ".var", ".var/app"]
            .iter()
            .any(|d| path == home.join(d))
}

fn move_files(hub: &Hub, why: &str, args: &Value) -> Result<String> {
    let mut moves = vec![];
    for one in args["files"].as_array().context("\"files\" is missing")? {
        let from = rules::real_entry(text(one, "from")?, &hub.home).context("Give full paths, without \"..\"")?;
        let to = rules::real_entry(text(one, "to")?, &hub.home).context("Give full paths, without \"..\"")?;
        from.symlink_metadata().with_context(|| format!("There is nothing at {}", from.display()))?;
        if too_big(&from, &hub.home) {
            bail!("{} is not something to move", from.display());
        }
        moves.push((from, to));
    }
    if moves.is_empty() {
        bail!("There is nothing to move");
    }
    let level = worst(moves.iter().flat_map(|(a, b)| [rules::change(a), rules::change(b)]));
    let what =
        moves.iter().map(|(a, b)| format!("{}\n  → {}", a.display(), b.display())).collect::<Vec<_>>().join("\n");
    let title = if moves.len() == 1 { "Move this?".into() } else { format!("Move these {} things?", moves.len()) };
    let step = hub.permit_undoable(Ask { level, title: &title, why, what: &shown(&what), note: "" })?;
    let mut done = 0;
    for (from, to) in &moves {
        let result = if hub.stopped() {
            Err(anyhow!("The user stopped it"))
        } else {
            (|| {
                if let Some(folder) = to.parent() {
                    fs::create_dir_all(folder)?;
                }
                hub.with_undo(|undo| {
                    undo::move_path(from, to)?;
                    undo.moved(from, to)
                })
            })()
        };
        if let Err(e) = result {
            return step.failed(anyhow!("{e:#}. {done} of {} were moved before that.", moves.len()));
        }
        done += 1;
    }
    step.done(format!("Moved {done}."))
}

fn trash_files(hub: &Hub, why: &str, args: &Value) -> Result<String> {
    let mut paths = vec![];
    for one in args["paths"].as_array().context("\"paths\" is missing")? {
        let path = rules::real_entry(one.as_str().unwrap_or_default(), &hub.home)
            .context("Give full paths, without \"..\"")?;
        path.symlink_metadata().with_context(|| format!("There is nothing at {}", path.display()))?;
        if too_big(&path, &hub.home) {
            bail!("{} is not something to throw away", path.display());
        }
        paths.push(path);
    }
    if paths.is_empty() {
        bail!("There is nothing to move to the Trash");
    }
    let level = worst(paths.iter().map(|p| rules::change(p)));
    let what = paths.iter().map(|p| p.display().to_string()).collect::<Vec<_>>().join("\n");
    let title = if paths.len() == 1 {
        "Move this to the Trash?".into()
    } else {
        format!("Move these {} things to the Trash?", paths.len())
    };
    let step = hub.permit_undoable(Ask { level, title: &title, why, what: &shown(&what), note: "" })?;
    let mut done = 0;
    for path in &paths {
        let result = if hub.stopped() {
            Err(anyhow!("The user stopped it"))
        } else {
            hub.with_undo(|undo| match undo::trash(path)? {
                Some(note) => undo.trashed(path, &note),
                None => undo.beyond(&format!("{} is still in the Trash", path.display())),
            })
        };
        if let Err(e) = result {
            return step.failed(anyhow!("{e:#}. {done} of {} were moved to the Trash before that.", paths.len()));
        }
        done += 1;
    }
    step.done(format!("Moved {done} to the Trash."))
}

fn undo_last(hub: &Hub, why: &str) -> Result<String> {
    let Some((_, about)) = hub.last_undo() else { bail!("There is nothing to undo") };
    let step = hub.permit(Ask {
        level: Level::Major,
        title: "Take back the last task?",
        why,
        what: &shown(&about),
        note: "",
    })?;
    match hub.undo() {
        Ok(said) => step.done(said),
        Err(e) => step.failed(e),
    }
}

/// Whether the user's own words ask for something to be remembered.
fn asked_to_remember(request: &str) -> bool {
    let low = request.to_lowercase();
    [
        "remember",
        "don't forget",
        "dont forget",
        "do not forget",
        "keep in mind",
        "from now on",
        "make a note",
        "note that",
    ]
    .iter()
    .any(|w| low.contains(w))
}

fn remember(hub: &Hub, why: &str, args: &Value) -> Result<String> {
    let (kind, fact) = (text(args, "kind")?, one_line(text(args, "fact")?, 500));
    if crate::store::secret(&fact) {
        bail!("That looks like a password, a key or a card number, and Jill never saves those");
    }
    let asked = !hub.in_job() && asked_to_remember(&hub.request());
    let free = asked || (!hub.in_job() && !crate::minds::memory_ask(&hub.home));
    let step = hub.permit(Ask {
        level: if free { Level::Free } else { Level::Each("") },
        title: "Remember this about you?",
        why,
        what: &shown(&fact),
        note: "",
    })?;
    let reason = if asked {
        "the user asked"
    } else if free {
        "saved automatically"
    } else {
        "the user agreed"
    };
    match hub.remember(kind, &fact, reason, args["replaces"].as_i64()) {
        Ok(id) => step.done(format!("Saved as number {id}.")),
        Err(e) => step.failed(e),
    }
}

fn recall(hub: &Hub, args: &Value) -> Result<String> {
    let found = hub.recall(args["about"].as_str().unwrap_or_default(), 40)?;
    Ok(if found.is_empty() {
        "Nothing is remembered about that.".into()
    } else {
        found.iter().map(|f| format!("{}. ({}) {}", f.id, f.kind, f.text)).collect::<Vec<_>>().join("\n")
    })
}

fn schedule_job(hub: &Hub, why: &str, args: &Value) -> Result<String> {
    let title = one_line(text(args, "title")?, 120);
    if title.is_empty() {
        bail!("Give a short title for the job.");
    }
    let request = text(args, "request")?.trim();
    if request.is_empty() {
        bail!("Give the request to run.");
    }
    if request.chars().count() > 4000 {
        bail!("The request is too long (4000 characters at most).");
    }
    let schedule = crate::jobs::validate_when(text(args, "when")?)?;
    let when_words = crate::jobs::describe_when(&schedule);
    let what = format!("Title: {}\nWhen: {}\nRequest:\n{}", shown(&title), shown(&when_words), shown(request));
    let step = hub.permit(Ask {
        level: Level::Each("This creates a scheduled job that runs on its own later."),
        title: "Schedule this job?",
        why,
        what: &what,
        note: "It will only look and answer on its own. Anything that would ask you will wait instead.",
    })?;
    match hub.schedule_job(&title, request, &schedule) {
        Ok(job) => step.done(format!("Scheduled \"{}\" (id: {}). {}", job.title, job.id, when_words)),
        Err(e) => step.failed(e),
    }
}

fn list_jobs(hub: &Hub) -> Result<String> {
    let jobs = hub.list_jobs()?;
    if jobs.is_empty() {
        return Ok("There are no scheduled jobs.".into());
    }
    let mut lines = vec![];
    for job in jobs {
        let kind = if job.once { "once" } else { "repeating" };
        let state = if job.paused { "paused" } else { "active" };
        let model = if job.model.is_empty() { "default" } else { &job.model };
        let last = match (job.last_run, job.last_result.as_deref()) {
            (Some(at), Some(res)) => format!(" | last run {at}: {res}"),
            (Some(at), None) => format!(" | last run {at}"),
            _ => String::new(),
        };
        lines.push(format!(
            "{} | {} | {} ({kind}, {state}, created {}, {}:{model}){last}\n  {}",
            job.id,
            job.title,
            job.calendar,
            job.created,
            job.agent,
            one_line(&job.request, 200)
        ));
    }
    Ok(lines.join("\n"))
}

fn cancel_job(hub: &Hub, why: &str, id: &str) -> Result<String> {
    let id = id.trim();
    let job = hub.find_job(id)?.context("There is no scheduled job with that id.")?;
    let step = hub.permit(Ask {
        level: Level::Free,
        title: "Cancel scheduled job",
        why,
        what: &shown(&format!("{}: {}", job.id, job.title)),
        note: "",
    })?;
    match hub.cancel_job(id) {
        Ok(job) => step.done(format!("Cancelled \"{}\" (id: {}).", job.title, job.id)),
        Err(e) => step.failed(e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_question_shows_what_changes_and_hides_nothing() {
        assert_eq!(difference(Some("a\nb\nc\n"), "a\nX\nc\n"), "- b\n+ X\n");
        assert_eq!(difference(Some("a\n"), "a\nb\n"), "+ b\n");
        assert_eq!(shown("ls \u{202e}txt\u{1b}[2K"), "ls \\u{202e}txt\\u{1b}[2K");
        assert_eq!(clip("é".repeat(20_000)).matches("left out").count(), 1);
        assert_eq!(one_line("a\n b   c", 4), "a b…");
    }

    #[test]
    fn memory_tools_are_hidden_when_memory_is_off() {
        let dir = tempfile::tempdir().unwrap();
        let names = |home: &Path| -> Vec<String> {
            list(false, home, false)
                .as_array()
                .unwrap()
                .iter()
                .filter_map(|t| t["name"].as_str().map(str::to_owned))
                .collect()
        };
        assert!(names(dir.path()).contains(&"remember".into()));
        assert!(names(dir.path()).contains(&"recall".into()));
        fs::create_dir_all(dir.path().join(".config/anarchy")).unwrap();
        fs::write(dir.path().join(".config/anarchy/jill.json"), r#"{"memory": false}"#).unwrap();
        assert!(!names(dir.path()).contains(&"remember".into()));
        assert!(!names(dir.path()).contains(&"recall".into()));
    }

    #[test]
    fn only_the_users_words_save_without_asking() {
        assert!(asked_to_remember("Remember that I like dark themes"));
        assert!(!asked_to_remember("I like dark themes"));
    }
}
