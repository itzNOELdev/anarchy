#![forbid(unsafe_code)]

mod apps;
mod config;
mod format;
mod proc_info;
mod safety;

use crate::apps::{load_entries, App, Entry};
use crate::config::{without_private, Extras, Paths, CHOICES, HOWS, SAVINGS};
use crate::format::{
    about, escape_systemd_unit, file_mtime_pair, file_mtime_secs, glob_paths, is_name, put,
    read_session, restore_mtime, say, windows_of, write_session, SessionLine,
};
use crate::proc_info::{minds_quitting, note};
use crate::safety::{name_in, DARING, IN_TERMINAL};
use regex::Regex;
use rustix::fs::{FlockOperation, Mode, OFlags, flock, fsync, openat, CWD};
use rustix::process::{Signal, kill_process, umask, Pid};
use serde_json::{json, Value};
use signal_hook::consts::SIGUSR1;
use signal_hook::flag;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::fs::{self, File};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

const HANDED_OVER_S: u64 = 15;
const TURN_S: u64 = 3;
const BROWSER_S: u64 = 10;

const WARNING: &str = "Commands left running are kept on this computer, and run again when a session opens.
Some do harm the second time: a download or an upload starts over, a script changes files
again, a half-done update runs twice, a message is sent once more. Anything run as root,
known to delete, or that looks like it has a password in it is left out, but what a script
does can't be known. Turning it off erases the commands that were kept.";

const DARE: &str = "Nothing dangerous is left out any more: what deletes runs again, what runs as root asks for
your password again or doesn't have to, and files are written over again. Commands are
kept as they were typed, passwords in them too, in a file only you can read. Only what
ends the session, such as a reboot, is still left out.";

const USAGE: &str = "usage: reynard session open [name] | save [--workspace] [name] | switch <name> | follow <name> [on|off] | reopen | list | remove <name> | pick [name|--last] | fresh [on|off] | commands [on|daredevil|off] | forget | saving [automatic|manual|off] | login [always|ask|offer|never] | app <app> [open|quiet|never] | apps";

fn fail(text: &str) -> ! {
    eprintln!("reynard-session: {text}");
    std::process::exit(1);
}

fn notify(args: &[String]) {
    let _ = Command::new("reynard-notification-send")
        .args(args)
        .status();
}

fn tell_hyprland(lua: &str) -> String {
    Command::new("hyprctl")
        .args(["eval", lua])
        .output()
        .ok()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_default()
}

fn hyprland_json(what: &str) -> Option<Value> {
    let out = Command::new("hyprctl")
        .args(["-j", what])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    serde_json::from_slice(&out.stdout).ok()
}

fn write_now() {
    tell_hyprland("require('default.hypr.session').write()");
}

fn open_now(paths: &Paths) -> Vec<BTreeMap<String, String>> {
    write_now();
    windows_of(&read_session(&paths.dir.join("now")))
        .into_iter()
        .cloned()
        .collect()
}

fn app_id_for(
    window: &BTreeMap<String, String>,
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
) -> String {
    App::from_window(window, None, paths, extras, rules, entries).id
}

fn hold_opening(paths: &Paths, at_login: bool) -> File {
    let _ = fs::create_dir_all(&paths.runtime);
    let lock_path = paths.runtime.join("reynard-session.lock");
    let fd = openat(
        CWD,
        &lock_path,
        OFlags::RDWR | OFlags::CREATE | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        Mode::from_raw_mode(0o600),
    )
    .unwrap_or_else(|e| fail(&format!("cannot open session lock: {e}")));
    let file = File::from(fd);
    let op = if at_login {
        FlockOperation::LockExclusive
    } else {
        FlockOperation::NonBlockingLockExclusive
    };
    let busy = match flock(&file, op) {
        Ok(()) => !at_login && tell_hyprland("assert(o.session.busy())") == "ok",
        Err(_) => true,
    };
    if busy {
        notify(&[say("reynard-i18n session.busy", &[])]);
        std::process::exit(1);
    }
    file
}

fn started_by_systemd(paths: &Paths, app_id: &str) -> bool {
    let in_cfg = paths.config.join(format!("autostart/{app_id}.desktop")).is_file();
    let in_xdg = Path::new(&format!("/etc/xdg/autostart/{app_id}.desktop")).is_file();
    if !in_cfg && !in_xdg {
        return false;
    }
    let unit = format!("app-{}@autostart.service", escape_systemd_unit(app_id));
    Command::new("systemctl")
        .args(["--user", "show", "-P", "LoadState", &unit])
        .output()
        .ok()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim() == "loaded")
        .unwrap_or(false)
}

fn make_plan(
    lines: &mut [SessionLine],
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
    too_soon: bool,
) -> Vec<App> {
    let mut win_idxs: Vec<usize> = lines
        .iter()
        .enumerate()
        .filter(|(_, (k, _))| k == "window")
        .map(|(i, _)| i)
        .collect();
    win_idxs.sort_by_key(|&i| {
        lines[i]
            .1
            .get("order")
            .and_then(|s| s.parse::<i64>().ok())
            .unwrap_or(0)
    });

    let mut starts: Vec<App> = Vec::new();
    let mut by_proc: HashMap<(String, String), usize> = HashMap::new();
    for idx in win_idxs {
        let mut app = App::build(&lines[idx].1, None, paths, extras, rules, entries, too_soon);
        let how = rules.get(&app.id).map(String::as_str).unwrap_or("open");
        if how == "never" || !app.reopens() {
            continue;
        }
        let pid_key = lines[idx].1.get("pid").cloned().unwrap_or_default();
        let proc_key = (pid_key, app.id.clone());
        let number = if let Some(&existing) = by_proc.get(&proc_key) {
            let allow_another = !app.once()
                && (app.terminal
                    || !app.url.is_empty()
                    || app.id == "stash"
                    || app
                        .entry
                        .as_ref()
                        .map(|e| !e.new_window.is_empty())
                        .unwrap_or(false));
            if allow_another {
                app.new_window = true;
                starts.push(app.clone());
                let n = starts.len();
                by_proc.insert(proc_key, n);
                n
            } else {
                existing
            }
        } else {
            starts.push(app.clone());
            let n = starts.len();
            by_proc.insert(proc_key, n);
            n
        };
        let fields = &mut lines[idx].1;
        fields.insert("launch".to_string(), number.to_string());
        fields.insert("name".to_string(), app.name(entries));
        fields.insert("icon".to_string(), app.icon());
        if how == "quiet" {
            fields.insert("quiet".to_string(), "1".to_string());
        }
    }
    starts
}

fn at_login(
    lines: &mut Vec<SessionLine>,
    starts: &mut Vec<Option<App>>,
    commands: &[String],
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
) -> HashSet<usize> {
    let mut others = HashSet::new();
    let mut ids: HashMap<String, usize> = HashMap::new();
    for (idx, opt) in starts.iter().enumerate() {
        if let Some(app) = opt {
            ids.entry(app.id.clone()).or_insert(idx + 1);
        }
    }
    let mut autostart = Vec::new();
    for p in glob_paths(&format!("{}/autostart/*.desktop", paths.config.display())) {
        if let Some(fname) = p.file_name()
            && let Some(stem) = fname.to_string_lossy().strip_suffix(".desktop")
        {
            autostart.push(stem.to_string());
        }
    }
    let mut candidates = Vec::new();
    let mut seen = HashSet::new();
    for c in commands {
        let id = c.strip_suffix(".desktop").unwrap_or(c).to_string();
        if seen.insert(id.clone()) {
            candidates.push(id);
        }
    }
    for a in &autostart {
        if seen.insert(a.clone()) {
            candidates.push(a.clone());
        }
    }
    let autostart_set: HashSet<String> = autostart.into_iter().collect();
    for app_id in candidates {
        let Some(entry) = entries.get(&app_id) else {
            continue;
        };
        let elsewhere = started_by_systemd(paths, &app_id);
        if entry.command(&[], false).is_empty() || (autostart_set.contains(&app_id) && !elsewhere) {
            continue;
        }
        let number = if let Some(&n) = ids.get(&app_id) {
            if elsewhere {
                for (k, f) in lines.iter_mut() {
                    if k == "window" && f.get("launch").map(String::as_str) == Some(&n.to_string()) {
                        f.insert("brief".to_string(), "1".to_string());
                    }
                }
            }
            n
        } else {
            let mut w = BTreeMap::new();
            let swm = entry
                .keys
                .get("StartupWMClass")
                .filter(|s| !s.is_empty())
                .cloned()
                .unwrap_or_else(|| app_id.clone());
            w.insert("class".to_string(), swm);
            let app = App::from_window(&w, Some(entry), paths, extras, rules, entries);
            let mut wf = app.window.clone();
            let n = starts.len() + 1;
            wf.insert("launch".to_string(), n.to_string());
            wf.insert("name".to_string(), app.name(entries));
            wf.insert("icon".to_string(), app.icon());
            wf.insert("order".to_string(), (1000 + n).to_string());
            wf.insert("brief".to_string(), "1".to_string());
            starts.push(Some(app));
            ids.insert(app_id, n);
            lines.push(("window".to_string(), wf));
            n
        };
        if elsewhere {
            others.insert(number);
        }
    }
    others
}

fn write_plan(paths: &Paths, src_path: &Path, lines: &[SessionLine]) {
    let saved = if src_path.is_file() {
        file_mtime_secs(src_path) as i64
    } else {
        0
    };
    let mut plan_fields = BTreeMap::new();
    plan_fields.insert("helper".to_string(), std::process::id().to_string());
    plan_fields.insert("saved".to_string(), saved.to_string());
    let mut out = vec![("plan".to_string(), plan_fields)];
    out.extend(lines.iter().cloned());
    write_session(&paths.plan, &out, false)
        .unwrap_or_else(|e| fail(&format!("cannot write the session plan: {e}")));
}

fn leave_running(
    starts: Vec<App>,
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
) -> Vec<Option<App>> {
    let running: HashSet<String> = open_now(paths)
        .into_iter()
        .map(|w| app_id_for(&w, paths, extras, rules, entries))
        .collect();
    starts
        .into_iter()
        .map(|mut app| {
            let is_running = running.contains(&app.id);
            app.new_window = app.new_window || is_running;
            let several = app.terminal
                || !app.url.is_empty()
                || app.id == "stash"
                || (!app.once()
                    && app
                        .entry
                        .as_ref()
                        .map(|e| !e.new_window.is_empty())
                        .unwrap_or(false));
            if several || !is_running {
                Some(app)
            } else {
                None
            }
        })
        .collect()
}

fn on_an_empty_one(lines: Vec<SessionLine>) -> Vec<SessionLine> {
    let now = hyprland_json("activeworkspace").unwrap_or(Value::Null);
    let all = hyprland_json("workspaces")
        .and_then(|v| v.as_array().cloned())
        .unwrap_or_default();
    let full: HashSet<i64> = all
        .iter()
        .filter(|w| w.get("windows").and_then(Value::as_i64).unwrap_or(0) > 0)
        .filter_map(|w| w.get("id").and_then(Value::as_i64))
        .collect();
    let active = now.get("id").and_then(Value::as_i64).unwrap_or(1);
    let first = if active > 0 {
        (active - 1) / 10 * 10 + 1
    } else {
        1
    };
    let there = std::iter::once(active)
        .chain(first..first + 10)
        .find(|&n| n > 0 && !full.contains(&n))
        .unwrap_or(0);
    if there == 0 {
        notify(&[say("reynard-i18n session.noRoom", &[])]);
        std::process::exit(1);
    }
    tell_hyprland(&format!("hl.dispatch(hl.dsp.focus({{ workspace = \"{there}\" }}))"));
    let mode = about(&lines)
        .and_then(|f| f.get("mode"))
        .map(String::as_str)
        .unwrap_or("");
    let alpha_re = Regex::new(r"^[a-z]+$").unwrap();
    if alpha_re.is_match(mode) {
        let _ = Command::new("reynard-hyprland-workspace-layout-toggle")
            .arg(mode)
            .output();
    }
    let mon_name = now
        .get("monitor")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    let mut out = Vec::new();
    for (kind, mut fields) in lines {
        if kind == "visit" {
            continue;
        }
        if fields.contains_key("workspace") {
            fields.insert("workspace".to_string(), there.to_string());
        }
        if kind == "window" {
            fields.insert("monitor".to_string(), mon_name.clone());
        } else if kind == "monitor" {
            fields.insert("name".to_string(), mon_name.clone());
            fields.insert("focused".to_string(), "1".to_string());
            fields.remove("display");
        }
        out.push((kind, fields));
    }
    out
}

fn open_session(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
    path: &Path,
    only: Option<&[String]>,
    commands: Option<&[String]>,
    without: &HashSet<usize>,
    too_soon: bool,
) {
    let lock = hold_opening(paths, commands.is_some());
    let mut lines = read_session(path);
    if about(&lines)
        .and_then(|f| f.get("only"))
        .is_some_and(|v| !v.is_empty())
    {
        lines = on_an_empty_one(lines);
    } else {
        let sname = paths.saved_name(path);
        if !sname.is_empty() && (commands.is_some() || (only.is_none() && open_now(paths).is_empty()))
        {
            paths.in_use_set(&sname);
        }
    }

    let mut starts: Vec<Option<App>> = make_plan(&mut lines, paths, extras, rules, entries, too_soon)
        .into_iter()
        .map(Some)
        .collect();
    for &n in without {
        if n > 0 && n <= starts.len() {
            starts[n - 1] = None;
        }
    }
    if !without.is_empty() {
        lines.retain(|(k, f)| {
            if k != "window" {
                return true;
            }
            match f.get("launch").and_then(|s| s.parse::<usize>().ok()) {
                Some(n) => !without.contains(&n),
                None => true,
            }
        });
    }
    if path == paths.reopened {
        let running: HashSet<String> = open_now(paths)
            .into_iter()
            .map(|w| app_id_for(&w, paths, extras, rules, entries))
            .collect();
        for app in starts.iter_mut().flatten() {
            app.new_window = running.contains(&app.id);
        }
    } else if commands.is_none() && only.is_none() {
        let flat: Vec<App> = starts.into_iter().flatten().collect();
        starts = leave_running(flat, paths, extras, rules, entries);
    }
    let others = if let Some(cmds) = commands {
        at_login(&mut lines, &mut starts, cmds, paths, extras, rules, entries)
    } else {
        HashSet::new()
    };
    if let Some(only_addrs) = only {
        let only_set: HashSet<&str> = only_addrs.iter().map(String::as_str).collect();
        for opt in &mut starts {
            if let Some(app) = opt {
                let addr = app.window.get("address").map(String::as_str).unwrap_or("");
                if !only_set.contains(addr) {
                    *opt = None;
                }
            }
        }
    }
    let wanted: HashSet<String> = starts
        .iter()
        .enumerate()
        .filter_map(|(i, a)| a.as_ref().map(|_| (i + 1).to_string()))
        .collect();
    let beside: Vec<SessionLine> = if path == paths.reopened {
        lines
            .iter()
            .filter(|(k, _)| k == "beside")
            .map(|(_, f)| {
                let mut nf = f.clone();
                let addr = f.get("address").cloned().unwrap_or_default();
                nf.insert("here".to_string(), addr);
                ("window".to_string(), nf)
            })
            .collect()
    } else {
        Vec::new()
    };
    lines.retain(|(k, f)| {
        matches!(k.as_str(), "monitor" | "visit" | "desk")
            || (k == "window"
                && f.get("launch")
                    .map(|l| wanted.contains(l))
                    .unwrap_or(false))
    });
    if wanted.is_empty() {
        if commands.is_none() && only.is_none() {
            notify(&[say("reynard-i18n session.allOpen", &[])]);
        }
        return;
    }

    let finished = Arc::new(AtomicBool::new(false));
    flag::register(SIGUSR1, Arc::clone(&finished))
        .unwrap_or_else(|e| fail(&format!("cannot listen for session completion: {e}")));

    let mut plan_lines = lines.clone();
    plan_lines.extend(beside);
    write_plan(paths, path, &plan_lines);
    let reply = tell_hyprland("o.session.expect()");
    if reply != "ok" {
        fail(&format!("Hyprland did not accept the session plan: {reply}"));
    }

    let gone: Arc<Mutex<BTreeMap<usize, App>>> = Arc::new(Mutex::new(BTreeMap::new()));
    let shared_ghostty = Arc::new(Mutex::new(()));
    let browsers: Arc<Vec<usize>> = Arc::new(
        starts
            .iter()
            .enumerate()
            .filter_map(|(i, opt)| {
                let n = i + 1;
                opt.as_ref()
                    .filter(|a| !a.chromium.is_empty() && !others.contains(&n))
                    .map(|_| n)
            })
            .collect(),
    );

    let shown: HashMap<String, usize> = lines
        .iter()
        .filter(|(k, _)| k == "monitor")
        .map(|(_, f)| {
            let ws = f.get("workspace").cloned().unwrap_or_default();
            let r = if f.get("focused").is_some_and(|v| !v.is_empty()) {
                0
            } else {
                1
            };
            (ws, r)
        })
        .collect();
    let mut rank: HashMap<usize, usize> = HashMap::new();
    for w in windows_of(&lines) {
        if let Some(n) = w.get("launch").and_then(|s| s.parse::<usize>().ok()) {
            let ws = w.get("workspace").map(String::as_str).unwrap_or("");
            let r = shown.get(ws).copied().unwrap_or(2);
            let cur = rank.entry(n).or_insert(2);
            if r < *cur {
                *cur = r;
            }
        }
    }

    let mut launch_order: Vec<(usize, App)> = starts
        .into_iter()
        .enumerate()
        .filter_map(|(i, opt)| opt.map(|a| (i + 1, a)))
        .collect();
    launch_order.sort_by_key(|(n, _)| (rank.get(n).copied().unwrap_or(2), *n));

    let home = paths.home.clone();
    for (number, app) in launch_order {
        if others.contains(&number) {
            continue;
        }
        if let Err(e) = app.prepare() {
            eprintln!("reynard-session: {}: {e}", app.id);
        }
        let command = app.command(entries);
        let plain = app.plain();
        let finished_c = Arc::clone(&finished);
        let gone_c = Arc::clone(&gone);
        let shared_c = Arc::clone(&shared_ghostty);
        let browsers_c = Arc::clone(&browsers);
        let home_c = home.clone();

        thread::spawn(move || {
            // Wait for browsers before starting web apps.
            if !app.url.is_empty() {
                let until = Instant::now() + Duration::from_secs(BROWSER_S);
                while Instant::now() < until
                    && browsers_c
                        .iter()
                        .any(|bn| tell_hyprland(&format!("assert(o.session.waits({bn}))")) == "ok")
                {
                    thread::sleep(Duration::from_millis(100));
                }
            }

            let spawn_cmd = |cmd_args: &[String]| -> Option<std::process::Child> {
                if cmd_args.is_empty() {
                    return None;
                }
                let mut full = Vec::new();
                if app.url.is_empty() {
                    full.extend([
                        "uwsm-app".to_string(),
                        "-a".to_string(),
                        app.id.clone(),
                        "-p".to_string(),
                        "OOMPolicy=continue".to_string(),
                        "--".to_string(),
                    ]);
                }
                full.extend(cmd_args.iter().cloned());
                let cwd = if app.terminal {
                    app.folder()
                } else {
                    home_c.clone()
                };
                Command::new(&full[0])
                    .args(&full[1..])
                    .current_dir(cwd)
                    .env("REYNARD_SESSION_LAUNCH", number.to_string())
                    .stdin(Stdio::null())
                    .stdout(Stdio::null())
                    .stderr(Stdio::null())
                    .spawn()
                    .ok()
            };

            let mut child = if app.is_ghostty() {
                let _g = shared_c.lock().unwrap();
                tell_hyprland(&format!("o.session.turn({number})"));
                let c = spawn_cmd(&command);
                if c.is_some() {
                    let until = Instant::now() + Duration::from_secs(TURN_S);
                    while Instant::now() < until
                        && tell_hyprland(&format!("assert(o.session.waits({number}))")) == "ok"
                    {
                        thread::sleep(Duration::from_millis(50));
                    }
                }
                c
            } else {
                spawn_cmd(&command)
            };

            let mut ok = child
                .as_mut()
                .and_then(|c| c.wait().ok())
                .map(|s| s.success())
                .unwrap_or(false);
            if !ok
                && command != plain
                && tell_hyprland(&format!("assert(o.session.waits({number}))")) == "ok"
            {
                let mut retry = spawn_cmd(&plain);
                ok = retry
                    .as_mut()
                    .and_then(|c| c.wait().ok())
                    .map(|s| s.success())
                    .unwrap_or(false);
            }
            if ok {
                let wait_until = Instant::now() + Duration::from_secs(HANDED_OVER_S);
                while Instant::now() < wait_until {
                    if finished_c.load(Ordering::SeqCst) {
                        return;
                    }
                    thread::sleep(Duration::from_millis(50));
                }
            }
            gone_c.lock().unwrap().insert(number, app);
            tell_hyprland(&format!("o.session.gone({number})"));
        });
    }

    drop(lock);

    while !finished.load(Ordering::SeqCst) {
        thread::sleep(Duration::from_millis(50));
    }
    let failed: Vec<App> = gone
        .lock()
        .unwrap()
        .iter()
        .filter(|(n, _)| tell_hyprland(&format!("assert(o.session.failed({n}))")) == "ok")
        .map(|(_, a)| a.clone())
        .collect();
    if !failed.is_empty() {
        let mut seen = HashSet::new();
        let names: Vec<String> = failed
            .iter()
            .map(|a| a.name(entries))
            .filter(|n| seen.insert(n.clone()))
            .collect();
        let mut nargs = vec![
            "-i".to_string(),
            failed[0].icon(),
            say("reynard-i18n session.failed", &[&names.join(", ")]),
            say("reynard-i18n session.failedHint", &[]),
            "--action".to_string(),
            say("reynard-i18n session.again", &[]),
            "reynard-session".to_string(),
            "again".to_string(),
            "--with".to_string(),
            path.to_string_lossy().into_owned(),
        ];
        for a in &failed {
            nargs.push(a.window.get("address").cloned().unwrap_or_default());
        }
        notify(&nargs);
    }
}

fn switch_child(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
    name: &str,
) {
    let path = paths.session_path(name).unwrap_or_else(|e| fail(&e));
    let mut lines = if !open_now(paths).is_empty() {
        read_session(&paths.dir.join("now"))
    } else {
        Vec::new()
    };
    note(paths, extras, rules, entries, &mut lines);
    paths.keep_up(&lines, rules, |w| app_id_for(w, paths, extras, rules, entries));
    let _ = put(&paths.in_use, "");
    if !windows_of(&lines).is_empty() && paths.saving() == "automatic" {
        for n in [2, 1] {
            let src = paths.dir.join(n.to_string());
            if src.exists() {
                let _ = fs::rename(&src, paths.dir.join((n + 1).to_string()));
            }
        }
        let _ = write_session(
            &paths.dir.join("1"),
            &without_private(&lines, rules, |w| app_id_for(w, paths, extras, rules, entries)),
            false,
        );
    }
    tell_hyprland("require('default.hypr.session').switching(true)");
    let mut remaining_clients: Option<Vec<Value>>;
    {
        let mut quitting = HashSet::new();
        for w in windows_of(&lines) {
            let app = App::from_window(w, None, paths, extras, rules, entries);
            if app.once()
                && let Some(pid) = w.get("pid").and_then(|s| s.parse::<u32>().ok())
                && minds_quitting(pid)
            {
                quitting.insert(pid);
            }
        }
        for &pid in &quitting {
            if let Some(p) = Pid::from_raw(pid as i32) {
                let _ = kill_process(p, Signal::TERM);
            }
        }
        if let Some(Value::Array(clients)) = hyprland_json("clients") {
            for c in clients {
                let cpid = c.get("pid").and_then(Value::as_u64).unwrap_or(0) as u32;
                if !quitting.contains(&cpid)
                    && let Some(addr) = c.get("address").and_then(Value::as_str)
                {
                    tell_hyprland(&format!(
                        "hl.dispatch(hl.dsp.window.close({{ window = \"address:{addr}\" }}))"
                    ));
                }
            }
        }
        let until = Instant::now() + Duration::from_secs_f64(paths.closing_s);
        loop {
            let cls = hyprland_json("clients").and_then(|v| v.as_array().cloned());
            match cls {
                Some(ref v) if v.is_empty() => {
                    remaining_clients = Some(Vec::new());
                    break;
                }
                Some(v) => {
                    remaining_clients = Some(v);
                }
                None => {
                    remaining_clients = None;
                    break;
                }
            }
            if Instant::now() >= until {
                break;
            }
            thread::sleep(Duration::from_millis(200));
        }
        write_now();
    }
    tell_hyprland("require('default.hypr.session').switching(false)");
    let Some(clients) = remaining_clients else {
        return;
    };
    if !clients.is_empty() {
        let there: HashSet<&str> = clients
            .iter()
            .filter_map(|c| c.get("address").and_then(Value::as_str))
            .collect();
        let mut seen = HashSet::new();
        let mut names = Vec::new();
        for w in windows_of(&lines) {
            if w.get("address").is_some_and(|a| there.contains(a.as_str())) {
                let n = App::from_window(w, None, paths, extras, rules, entries).name(entries);
                if seen.insert(n.clone()) {
                    names.push(n);
                }
            }
        }
        let label = if names.is_empty() {
            clients[0]
                .get("class")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string()
        } else {
            names.join(", ")
        };
        notify(&[
            say("reynard-i18n session.notClosed", &[&label]),
            say("reynard-i18n session.notClosedHint", &[name]),
            "--action".to_string(),
            say("reynard-i18n session.openAnyway", &[]),
            "reynard-session".to_string(),
            "open".to_string(),
            name.to_string(),
        ]);
        return;
    }
    open_session(paths, extras, rules, entries, &path, None, None, &HashSet::new(), false);
}

fn switch_to(paths: &Paths, name: &str) {
    let path = paths.session_path(name).unwrap_or_else(|e| fail(&e));
    if !path.is_file() {
        fail(&format!("there is no session called {name:?}"));
    }
    let lock = hold_opening(paths, false);
    drop(lock);
    let exe = std::env::current_exe().unwrap_or_else(|_| PathBuf::from("spoor"));
    let _ = Command::new("setsid")
        .arg("-f")
        .arg(exe)
        .args(["_switch-child", name])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap_or_else(|e| fail(&format!("cannot spawn switch helper: {e}")));
}

fn reopen(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
) {
    let mut lines;
    loop {
        let reopened_json = serde_json::to_string(&paths.reopened.to_string_lossy().into_owned()).unwrap_or_default();
        tell_hyprland(&format!("require('default.hypr.session').reopen({reopened_json})"));
        lines = read_session(&paths.reopened);
        if windows_of(&lines).is_empty() {
            notify(&[say("reynard-i18n session.nothingClosed", &[])]);
            return;
        }
        let mut copy = lines.clone();
        if !make_plan(&mut copy, paths, extras, rules, entries, false).is_empty() {
            break;
        }
    }
    let mut ws = String::new();
    let mut mon = String::new();
    if let Some((_, fields)) = lines.iter_mut().find(|(k, _)| k == "window") {
        fields.insert("order".to_string(), "0".to_string());
        fields.insert("reopened".to_string(), "1".to_string());
        ws = fields.get("workspace").cloned().unwrap_or_default();
        mon = fields.get("monitor").cloned().unwrap_or_default();
    }
    let mons: HashSet<String> = hyprland_json("monitors")
        .and_then(|v| v.as_array().cloned())
        .unwrap_or_default()
        .into_iter()
        .filter_map(|m| m.get("name").and_then(Value::as_str).map(str::to_string))
        .collect();
    if mons.contains(&mon) && !ws.starts_with("special:") {
        let mut mf = BTreeMap::new();
        mf.insert("name".to_string(), mon);
        mf.insert("workspace".to_string(), ws);
        mf.insert("focused".to_string(), "1".to_string());
        lines.push(("monitor".to_string(), mf));
    }
    write_session(&paths.reopened, &lines, false)
        .unwrap_or_else(|e| fail(&format!("cannot write the window to reopen: {e}")));
    open_session(paths, extras, rules, entries, &paths.reopened, None, None, &HashSet::new(), false);
}

fn follow(paths: &Paths, name: &str, on: bool) {
    let path = paths.session_path(name).unwrap_or_else(|e| fail(&e));
    let mt = file_mtime_pair(&path);
    let mut lines = read_session(&path);
    if about(&lines).is_none() {
        lines.insert(0, ("session".to_string(), BTreeMap::new()));
    }
    if about(&lines)
        .and_then(|f| f.get("only"))
        .is_some_and(|v| !v.is_empty())
    {
        fail("a workspace saved by itself can't follow");
    }
    if let Some((_, f)) = lines.iter_mut().find(|(k, _)| k == "session") {
        f.remove("follows");
        if on {
            f.insert("follows".to_string(), "1".to_string());
        }
    }
    write_session(&path, &lines, false)
        .unwrap_or_else(|e| fail(&format!("cannot update {}: {e}", path.display())));
    if let Some(times) = mt {
        restore_mtime(&path, times);
    }
}

fn keep(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
    path: &Path,
    workspace: &str,
) -> Vec<u32> {
    let now_path = paths.dir.join("now");
    let mut lines = read_session(&now_path);
    note(paths, extras, rules, entries, &mut lines);
    for (k, f) in &mut lines {
        if k == "session" {
            f.insert("kept".to_string(), "1".to_string());
        }
    }
    if !workspace.is_empty() {
        let mode = say("reynard-hyprland-workspace-layout-current", &[]);
        lines.retain(|(k, f)| {
            k == "session"
                || (f.get("workspace").map(String::as_str) == Some(workspace) && k != "waiting")
        });
        for (k, f) in &mut lines {
            if k == "session" {
                f.insert("only".to_string(), workspace.to_string());
                f.insert("mode".to_string(), mode.clone());
            }
        }
        if windows_of(&lines).is_empty() {
            fail("there is nothing on this workspace");
        }
    }
    if path == now_path {
        paths.keep_up(&lines, rules, |w| app_id_for(w, paths, extras, rules, entries));
    }
    if path != now_path || paths.saving() == "automatic" {
        write_session(
            path,
            &without_private(&lines, rules, |w| app_id_for(w, paths, extras, rules, entries)),
            false,
        )
        .unwrap_or_else(|e| fail(&format!("cannot save {}: {e}", path.display())));
    } else {
        for old in [path, paths.inside.as_path()] {
            if old.exists() {
                let _ = fs::remove_file(old);
            }
        }
    }
    let mut pids = BTreeSet::new();
    for w in windows_of(&lines) {
        let app = App::from_window(w, None, paths, extras, rules, entries);
        if app.once()
            && let Some(pid) = w.get("pid").and_then(|s| s.parse::<u32>().ok())
        {
            pids.insert(pid);
        }
    }
    pids.into_iter().collect()
}

fn look(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
) {
    let now_path = paths.dir.join("now");
    let mut lines = read_session(&now_path);
    let told: Vec<BTreeMap<String, String>> = windows_of(&lines).into_iter().cloned().collect();
    note(paths, extras, rules, entries, &mut lines);
    paths.keep_up(&lines, rules, |w| app_id_for(w, paths, extras, rules, entries));
    if paths.saving() != "automatic" {
        return;
    }
    let mut seen: Vec<SessionLine> = lines
        .iter()
        .filter(|(k, _)| k == "session")
        .map(|(k, f)| {
            let mut m = BTreeMap::new();
            m.insert("id".to_string(), f.get("id").cloned().unwrap_or_default());
            (k.clone(), m)
        })
        .collect();
    for (before, window) in told.iter().zip(windows_of(&lines).into_iter()) {
        let id = app_id_for(window, paths, extras, rules, entries);
        if rules.get(&id).map(String::as_str) == Some("never") {
            let mut m = BTreeMap::new();
            m.insert("address".to_string(), window.get("address").cloned().unwrap_or_default());
            m.insert("pid".to_string(), window.get("pid").cloned().unwrap_or_default());
            m.insert("private".to_string(), "1".to_string());
            seen.push(("window".to_string(), m));
            continue;
        }
        let mut diff = BTreeMap::new();
        for (k, v) in window {
            if before.get(k) != Some(v) {
                diff.insert(k.clone(), v.clone());
            }
        }
        if !diff.is_empty() {
            diff.insert("address".to_string(), window.get("address").cloned().unwrap_or_default());
            diff.insert("pid".to_string(), window.get("pid").cloned().unwrap_or_default());
            seen.push(("window".to_string(), diff));
        }
    }
    if seen != read_session(&paths.inside) {
        let _ = write_session(&paths.inside, &seen, true);
    }
    if let Ok(f) = File::open(&now_path) {
        let _ = fsync(&f);
    }
}

fn list_apps(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
) -> Vec<Value> {
    let mut found: BTreeMap<String, Value> = BTreeMap::new();
    let mut lines = read_session(&paths.dir.join("now"));
    note(paths, extras, rules, entries, &mut lines);
    let now_wins: Vec<BTreeMap<String, String>> = windows_of(&lines).into_iter().cloned().collect();
    let now_len = now_wins.len();
    let mut all_wins = now_wins;
    let mut hist_paths = glob_paths(&format!("{}/[1-3]", paths.dir.display()));
    hist_paths.extend(glob_paths(&format!("{}/*", paths.saved.display())));
    for hp in hist_paths {
        for w in windows_of(&read_session(&hp)) {
            all_wins.push(w.clone());
        }
    }
    for (idx, w) in all_wins.iter().enumerate() {
        let app = App::from_window(w, None, paths, extras, rules, entries);
        let loose = app.loose();
        if !loose.is_empty() || idx < now_len {
            let def_how = if !loose.is_empty() && !paths.replays() {
                "never"
            } else {
                "open"
            };
            let how = rules.get(&app.id).map(String::as_str).unwrap_or(def_how);
            found.entry(app.id.clone()).or_insert_with(|| {
                json!({
                    "id": app.id,
                    "name": app.name(entries),
                    "icon": app.icon(),
                    "kind": if !loose.is_empty() { "loose" } else { "app" },
                    "reopens": app.reopens() || !loose.is_empty(),
                    "how": how,
                })
            });
        }
        let prog_name = w
            .get("program")
            .and_then(|s| s.split('\0').next())
            .filter(|s| !s.is_empty())
            .map(str::to_string)
            .or_else(|| {
                if app.terminal {
                    let raw = w
                        .get("command")
                        .filter(|s| !s.is_empty())
                        .or_else(|| w.get("dared"))
                        .map(String::as_str)
                        .unwrap_or("");
                    let parts: Vec<String> = raw.split('\0').map(str::to_string).collect();
                    let n = name_in(&parts);
                    (!n.is_empty()).then_some(n)
                } else {
                    None
                }
            })
            .unwrap_or_default();
        if !prog_name.is_empty()
            && (!extras.programs.contains_key(&prog_name)
                || rules.contains_key(&format!("{IN_TERMINAL}{prog_name}")))
        {
            let key = format!("{IN_TERMINAL}{prog_name}");
            found.insert(
                key.clone(),
                json!({
                    "id": key,
                    "name": prog_name,
                    "icon": "",
                    "kind": "program",
                    "reopens": true,
                    "how": extras.program_rule(paths, rules, &prog_name),
                }),
            );
        }
    }
    for (app_id, how) in rules {
        if let Some(name) = app_id.strip_prefix(IN_TERMINAL) {
            found.entry(app_id.clone()).or_insert_with(|| {
                json!({
                    "id": app_id,
                    "name": name,
                    "icon": "",
                    "kind": "program",
                    "reopens": true,
                    "how": how,
                })
            });
        } else if !found.contains_key(app_id) && (how != "open" || entries.contains_key(app_id)) {
            let entry = entries.get(app_id);
            found.insert(
                app_id.clone(),
                json!({
                    "id": app_id,
                    "name": entry.and_then(|e| e.keys.get("Name")).map(String::as_str).unwrap_or(app_id),
                    "icon": entry.and_then(|e| e.keys.get("Icon")).map(String::as_str).unwrap_or(""),
                    "kind": "app",
                    "reopens": true,
                    "how": how,
                }),
            );
        }
    }
    let mut out: Vec<Value> = found.into_values().collect();
    out.sort_by_key(|v| {
        v.get("name")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_ascii_lowercase()
    });
    out
}

fn list_sessions(
    paths: &Paths,
    extras: &Extras,
    rules: &BTreeMap<String, String>,
    entries: &BTreeMap<String, Entry>,
    pattern: &str,
) -> Vec<Value> {
    let mut files: Vec<PathBuf> = glob_paths(pattern)
        .into_iter()
        .filter(|p| !p.to_string_lossy().ends_with(".new"))
        .collect();
    files.sort_by(|a, b| file_mtime_secs(b).total_cmp(&file_mtime_secs(a)));
    let login_path = paths.at_login_path();
    let newest = paths.newest_saved();
    let manual_no_pick = paths.saving() == "manual" && paths.picked().is_empty();

    files
        .into_iter()
        .map(|p| {
            let lines = read_session(&p);
            let wins = windows_of(&lines);
            let mut apps_map: BTreeMap<String, Value> = BTreeMap::new();
            let mut workspaces = HashSet::new();
            for w in &wins {
                workspaces.insert(w.get("workspace").cloned().unwrap_or_default());
                let app = App::from_window(w, None, paths, extras, rules, entries);
                apps_map.entry(app.id.clone()).or_insert_with(|| {
                    json!({
                        "name": app.name(entries),
                        "icon": app.icon(),
                    })
                });
            }
            let ab = about(&lines);
            let name = p
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default();
            json!({
                "name": name,
                "follows": ab.and_then(|f| f.get("follows")).is_some_and(|v| !v.is_empty()),
                "only": ab.and_then(|f| f.get("only")).is_some_and(|v| !v.is_empty()),
                "login": p == login_path || (manual_no_pick && newest.as_ref() == Some(&p)),
                "saved": file_mtime_secs(&p) as i64,
                "workspaces": workspaces.len(),
                "apps": apps_map.into_values().collect::<Vec<_>>(),
            })
        })
        .collect()
}

fn ask_name() -> String {
    let mut name = String::new();
    let mut note = say("reynard-i18n session.nameHint", &[]);
    loop {
        let prompt = say("reynard-i18n session.name", &[]);
        let out = Command::new("reynard-menu-input")
            .args([&prompt, "--value", &name, "--note", &note, "--width", "420"])
            .output()
            .unwrap_or_else(|e| fail(&format!("cannot run reynard-menu-input: {e}")));
        name = String::from_utf8_lossy(&out.stdout).trim().to_string();
        if !out.status.success() || name.is_empty() {
            std::process::exit(0);
        }
        if is_name(&name) {
            return name;
        }
        note = say("reynard-i18n session.nameWrong", &[]);
    }
}

fn save_setting(path: &Path, text: &str) {
    put(path, text).unwrap_or_else(|e| fail(&format!("cannot save {}: {e}", path.display())));
}

fn remove_if_present(path: &Path) {
    if let Err(e) = fs::remove_file(path)
        && e.kind() != std::io::ErrorKind::NotFound
    {
        fail(&format!("cannot remove {}: {e}", path.display()));
    }
}

fn main() {
    let _ = umask(Mode::from_raw_mode(0o077));
    let argv: Vec<String> = std::env::args().skip(1).collect();
    let command = argv.first().map(String::as_str).unwrap_or("help");
    let args = if argv.is_empty() { &[][..] } else { &argv[1..] };

    let paths = Paths::from_env();
    let extras = Extras::load(&paths);
    let rules = paths.read_rules();
    let entries = load_entries(&paths);

    match command {
        "_switch-child" if args.len() == 1 => {
            switch_child(&paths, &extras, &rules, &entries, &args[0]);
        }
        "open" => {
            if args.first().map(String::as_str) == Some("--login") {
                let fresh = args.get(1).map(String::as_str) == Some("--fresh");
                let too_soon = paths.watch_for_loops();
                let mut rest: Vec<String> = args[if fresh { 2 } else { 1 }..].to_vec();
                let mut left = HashSet::new();
                if let Some(first) = rest.first()
                    && let Some(raw) = first.strip_prefix("--without=")
                {
                    for tok in raw.split(',') {
                        if let Ok(n) = tok.parse::<usize>() {
                            left.insert(n);
                        }
                    }
                    rest.remove(0);
                }
                let target = if fresh {
                    PathBuf::new()
                } else {
                    paths.at_login_path()
                };
                open_session(&paths, &extras, &rules, &entries, &target, None, Some(&rest), &left, too_soon);
            } else if args.first().map(String::as_str) == Some("--earlier") {
                let which = args.get(1).map(String::as_str).unwrap_or("");
                if args.len() != 2 || !matches!(which, "1" | "2" | "3") {
                    fail("there is no such earlier session");
                }
                let p = paths.dir.join(which);
                if !p.is_file() {
                    fail("there is no such earlier session");
                }
                open_session(&paths, &extras, &rules, &entries, &p, None, None, &HashSet::new(), false);
            } else {
                let p = if let Some(name) = args.first() {
                    paths.session_path(name).unwrap_or_else(|e| fail(&e))
                } else {
                    paths.dir.join("last")
                };
                if !p.is_file() {
                    if let Some(name) = args.first() {
                        fail(&format!("there is no session called {name:?}"));
                    } else {
                        fail("there is no last session");
                    }
                }
                open_session(&paths, &extras, &rules, &entries, &p, None, None, &HashSet::new(), false);
            }
        }
        "again" if args.len() > 1 && paths.is_ours(Path::new(&args[0])) => {
            open_session(
                &paths,
                &extras,
                &rules,
                &entries,
                Path::new(&args[0]),
                Some(&args[1..]),
                None,
                &HashSet::new(),
                false,
            );
        }
        "ask" => {
            let p = paths.at_login_path();
            let mut lines = read_session(&p);
            make_plan(&mut lines, &paths, &extras, &rules, &entries, false);
            lines.retain(|(_, f)| f.contains_key("launch"));
            write_plan(&paths, &p, &lines);
            tell_hyprland("o.session.asked()");
        }
        "gave-up" => {
            let mut nargs = vec![
                say("reynard-i18n session.gaveUp", &[]),
                say("reynard-i18n session.gaveUpHint", &[]),
                "--action".to_string(),
                say("reynard-i18n session.openNow", &[]),
                "reynard-session".to_string(),
                "open".to_string(),
            ];
            let p = paths.picked();
            if !p.is_empty() {
                nargs.push(p);
            }
            notify(&nargs);
        }
        "offer" => {
            let mut lines = read_session(&paths.at_login_path());
            let starts = make_plan(&mut lines, &paths, &extras, &rules, &entries, false);
            let mut seen = HashSet::new();
            let names: Vec<String> = starts
                .iter()
                .map(|a| a.name(&entries))
                .filter(|n| seen.insert(n.clone()))
                .collect();
            if !names.is_empty() {
                let shown = if names.len() > 3 {
                    format!("{} +{}", names[..3].join(", "), names.len() - 3)
                } else {
                    names.join(", ")
                };
                let mut nargs = vec![
                    say("reynard-i18n session.offer", &[]),
                    shown,
                    "--action".to_string(),
                    say("reynard-i18n session.openNow", &[]),
                    "reynard-session".to_string(),
                    "open".to_string(),
                ];
                let p = paths.picked();
                if !p.is_empty() {
                    nargs.push(p);
                }
                notify(&nargs);
            }
        }
        "saving" if args.is_empty() || (args.len() == 1 && SAVINGS.contains(&args[0].as_str())) => {
            if args.is_empty() {
                println!("{}", paths.saving());
            } else {
                save_setting(&paths.saving, &format!("{}\n", args[0]));
                if args[0] != "automatic" {
                    for p in glob_paths(&format!("{}/[1-3]", paths.dir.display())) {
                        remove_if_present(&p);
                    }
                    remove_if_present(&paths.inside);
                }
                paths.renew_last();
            }
        }
        "save" if args.iter().filter(|a| a.as_str() != "--workspace").count() < 2 => {
            let has_ws = args.iter().any(|a| a == "--workspace");
            let ws_id = if has_ws {
                hyprland_json("activeworkspace")
                    .and_then(|v| v.get("id").and_then(Value::as_i64))
                    .filter(|&id| id != 0)
                    .unwrap_or_else(|| fail("cannot determine the active workspace"))
            } else {
                0
            };
            let rest: Vec<&str> = args
                .iter()
                .map(String::as_str)
                .filter(|&a| a != "--workspace")
                .collect();
            let name = rest
                .first()
                .map(|s| (*s).to_string())
                .unwrap_or_else(ask_name);
            let path = paths.session_path(&name).unwrap_or_else(|e| fail(&e));
            let follows = about(&read_session(&path))
                .and_then(|f| f.get("follows"))
                .is_some_and(|v| !v.is_empty());
            if tell_hyprland("require('default.hypr.session').write()") != "ok" {
                fail("cannot read the current session from Hyprland");
            }
            if ws_id != 0 {
                keep(&paths, &extras, &rules, &entries, &path, &ws_id.to_string());
            } else {
                keep(&paths, &extras, &rules, &entries, &path, "");
                paths.in_use_set(&name);
                if follows {
                    follow(&paths, &name, true);
                }
            }
            paths.renew_last();
            if rest.is_empty() {
                notify(&[
                    say("reynard-i18n session.saved", &[&name]),
                    say("reynard-i18n session.savedHint", &[]),
                ]);
            }
        }
        "switch" if args.len() == 1 => switch_to(&paths, &args[0]),
        "reopen" if args.is_empty() => reopen(&paths, &extras, &rules, &entries),
        "follow" if !args.is_empty() && (args.len() == 1 || (args.len() == 2 && matches!(args[1].as_str(), "on" | "off"))) => {
            let p = paths.session_path(&args[0]).unwrap_or_else(|e| fail(&e));
            if !p.is_file() {
                fail(&format!("there is no session called {:?}", args[0]));
            }
            if args.len() == 1 {
                let on = about(&read_session(&p))
                    .and_then(|f| f.get("follows"))
                    .is_some_and(|v| !v.is_empty());
                println!("{}", if on { "on" } else { "off" });
            } else {
                follow(&paths, &args[0], args[1] == "on");
            }
        }
        "keep" => {
            for pid in keep(&paths, &extras, &rules, &entries, &paths.dir.join("now"), "") {
                println!("{pid}");
            }
        }
        "look" => look(&paths, &extras, &rules, &entries),
        "list" => {
            let pat = if args.iter().any(|a| a == "--earlier") {
                format!("{}/[1-3]", paths.dir.display())
            } else {
                format!("{}/*", paths.saved.display())
            };
            let sessions = list_sessions(&paths, &extras, &rules, &entries, &pat);
            if args.iter().any(|a| a == "--json") {
                println!("{}", serde_json::to_string(&sessions).unwrap_or_else(|_| "[]".to_string()));
            } else {
                for s in sessions {
                    println!("{}", s.get("name").and_then(Value::as_str).unwrap_or(""));
                }
            }
        }
        "remove" if args.len() == 1 => {
            let p = paths.session_path(&args[0]).unwrap_or_else(|e| fail(&e));
            if fs::remove_file(p).is_err() {
                fail(&format!("there is no session called {:?}", args[0]));
            }
            paths.renew_last();
        }
        "pick" if args.len() < 2 => {
            if args.is_empty() {
                println!("{}", paths.picked());
            } else if args[0] == "--last" {
                save_setting(&paths.picked, "");
            } else {
                let p = paths.session_path(&args[0]).unwrap_or_else(|e| fail(&e));
                if p.is_file() {
                    save_setting(&paths.picked, &format!("{}\n", args[0]));
                } else {
                    fail(&format!("there is no session called {:?}", args[0]));
                }
            }
        }
        "fresh" if args.is_empty() || (args.len() == 1 && matches!(args[0].as_str(), "on" | "off")) => {
            if args.is_empty() {
                println!("{}", if paths.fresh.exists() { "on" } else { "off" });
            } else if args[0] == "on" {
                save_setting(&paths.fresh, "");
            } else {
                remove_if_present(&paths.fresh);
            }
        }
        "commands" if args.is_empty() || (args.len() == 1 && matches!(args[0].as_str(), "on" | "off" | DARING)) => {
            if args.is_empty() {
                println!("{}", paths.level());
            } else if args[0] == DARING {
                save_setting(&paths.replay, &format!("{DARING}\n"));
                println!("{DARE}");
            } else if args[0] == "on" {
                save_setting(&paths.replay, "on\n");
                paths.forget_commands(&["dared"]);
                println!("{WARNING}");
            } else {
                remove_if_present(&paths.replay);
                paths.forget_commands(&["command", "dared"]);
            }
        }
        "forget" => {
            for p in glob_paths(&format!("{}/[1-3]", paths.dir.display())) {
                remove_if_present(&p);
            }
            remove_if_present(&paths.dir.join("last"));
            remove_if_present(&paths.inside);
        }
        "login" if args.is_empty() || (args.len() == 1 && CHOICES.contains(&args[0].as_str())) => {
            if let Some(c) = args.first() {
                save_setting(&paths.choice, &format!("{c}\n"));
            } else {
                println!("{}", paths.login_choice());
            }
        }
        "app" if !args.is_empty() && (args.len() == 1 || (args.len() == 2 && HOWS.contains(&args[1].as_str()))) => {
            let mut rules = paths.read_rules();
            if args.len() == 1 {
                println!("{}", rules.get(&args[0]).map(String::as_str).unwrap_or("open"));
            } else {
                rules.remove(&args[0]);
                let raw_prog = args[0].strip_prefix(IN_TERMINAL).unwrap_or(&args[0]);
                if args[1] != "open"
                    || (!entries.contains_key(&args[0]) && !extras.programs.contains_key(raw_prog))
                {
                    rules.insert(args[0].clone(), args[1].clone());
                }
                let text: String = rules
                    .iter()
                    .map(|(k, v)| format!("{v} {k}\n"))
                    .collect();
                save_setting(&paths.rules, &text);
            }
        }
        "apps" => {
            let apps = list_apps(&paths, &extras, &rules, &entries);
            if args.iter().any(|a| a == "--json") {
                println!("{}", serde_json::to_string(&apps).unwrap_or_else(|_| "[]".to_string()));
            } else {
                for a in apps {
                    let id = a.get("id").and_then(Value::as_str).unwrap_or("");
                    let name = a.get("name").and_then(Value::as_str).unwrap_or("");
                    let how = if a.get("reopens").and_then(Value::as_bool).unwrap_or(false) {
                        a.get("how").and_then(Value::as_str).unwrap_or("open")
                    } else {
                        "-"
                    };
                    println!("{id}\t{how}\t{name}");
                }
            }
        }
        _ => fail(USAGE),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::format::{decode, encode};
    use crate::proc_info::{chats_in_database, chats_in_files, shells_by_window};
    use crate::safety::{may_dare, may_repeat};
    use tempfile::TempDir;

    fn test_paths(tmp: &Path) -> Paths {
        let mut p = Paths::from_env();
        p.home = tmp.join("home").to_string_lossy().into_owned();
        p.config = tmp.join("config");
        p.runtime = tmp.join("run");
        p.dir = tmp.join("state/reynard/sessions");
        p.saved = p.dir.join("saved");
        p.choice = p.config.join("reynard/defaults/session");
        p.picked = PathBuf::from(format!("{}-name", p.choice.display()));
        p.fresh = PathBuf::from(format!("{}-fresh", p.choice.display()));
        p.saving = PathBuf::from(format!("{}-saving", p.choice.display()));
        p.replay = PathBuf::from(format!("{}-commands", p.choice.display()));
        p.rules = p.config.join("reynard/session-apps");
        p.inside = p.dir.join("inside");
        p.dared = p.dir.join("dared");
        p.plan = p.runtime.join("reynard-session-plan");
        p.reopened = p.runtime.join("reynard-session-reopened");
        p.in_use = p.runtime.join("reynard-session-in-use");
        p
    }

    #[test]
    fn encode_decode_roundtrip_and_names() {
        let s = "a %20 plan\twith\nctrl%";
        assert_eq!(decode(&encode(s)), s);
        assert_eq!(format::url_unquote("caf%C3%A9/%E7%8C%AB%"), "café/猫%");
        let app = "org.example.Café-猫";
        assert_eq!(format::unescape_systemd_unit(&format::escape_systemd_unit(app)), app);
        assert!(is_name("Work"));
        assert!(is_name("Two words"));
        for bad in ["", "../last", ".hidden", "-flag", "a/b", "x.new", "bad\nname"] {
            assert!(!is_name(bad), "should reject {bad:?}");
        }
    }

    #[test]
    fn replay_safety_guards() {
        let mut extras = Extras::default();
        extras.once.insert("rm".to_string(), true);

        let v = |xs: &[&str]| xs.iter().map(|s| (*s).to_string()).collect::<Vec<_>>();
        for bad in [
            v(&["sudo", "serve"]),
            v(&["env", "A=1", "sudo", "serve"]),
            v(&["bash", "-c", "cd /x && rm -rf y"]),
            v(&["/usr/bin/rm", "x"]),
            v(&["mkfs.ext4", "x"]),
            v(&["serve", "--password=x"]),
            v(&["serve", "--api-key", "x"]),
            v(&["serve", "TOKEN=x"]),
            v(&["mysql", "-px"]),
            v(&["curl", "-u", "a:b", "x"]),
            v(&["serve", "https://a:b@x"]),
            v(&["serve", "a\nb"]),
            v(&[]),
        ] {
            assert!(!may_repeat(&extras, &bad), "should reject {bad:?}");
        }
        for good in [
            v(&["npm", "run", "dev"]),
            v(&["serve", "--port", "80", "a b"]),
            v(&["vim", "compass.txt"]),
            v(&["ssh", "me@host"]),
        ] {
            assert!(may_repeat(&extras, &good), "should allow {good:?}");
        }
        for dare_bad in [
            v(&["reboot"]),
            v(&["sudo", "reboot"]),
            v(&["systemctl", "--user", "exit"]),
            v(&["hyprctl", "dispatch", "exit"]),
            v(&["serve", "a\nb"]),
        ] {
            assert!(!may_dare(&dare_bad), "may_dare should reject {dare_bad:?}");
        }
    }

    #[test]
    fn chats_from_files_and_sqlite() {
        let tmp = TempDir::new().unwrap();
        let one_dir = tmp.path().join("agents/one");
        let two_dir = tmp.path().join("agents/two");
        let chat_dir = tmp.path().join("chats/one");
        fs::create_dir_all(&one_dir).unwrap();
        fs::create_dir_all(&two_dir).unwrap();
        fs::create_dir_all(&chat_dir).unwrap();

        let now = proc_info::now_secs();
        let cfile = chat_dir.join("20261230_mine.jsonl");
        fs::write(&cfile, serde_json::json!({"cwd": one_dir}).to_string()).unwrap();
        let pat = format!("{}/chats/*/*_ID.jsonl", tmp.path().display());
        let found = chats_in_files(&pat, now - 60.0, &one_dir.to_string_lossy());
        assert_eq!(found.len(), 1);
        assert_eq!(found[0].1, "mine");
        assert!(found[0].2);

        let db_path = tmp.path().join("chats/wise.db");
        let conn = rusqlite::Connection::open(&db_path).unwrap();
        conn.execute(
            "create table session_v2 (id text, parent_id text, directory text, time_updated integer)",
            [],
        )
        .unwrap();
        let now_ms = (now * 1000.0) as i64;
        conn.execute(
            "insert into session_v2 values (?1, null, ?2, ?3)",
            rusqlite::params!["ses_old", one_dir.to_string_lossy().as_ref(), now_ms - 9_000_000],
        )
        .unwrap();
        conn.execute(
            "insert into session_v2 values (?1, null, ?2, ?3)",
            rusqlite::params!["ses_mine", one_dir.to_string_lossy().as_ref(), now_ms + 1000],
        )
        .unwrap();
        conn.execute(
            "insert into session_v2 values (?1, 'ses_mine', ?2, ?3)",
            rusqlite::params!["ses_child", one_dir.to_string_lossy().as_ref(), now_ms + 5000],
        )
        .unwrap();
        conn.execute(
            "insert into session_v2 values (?1, null, ?2, ?3)",
            rusqlite::params!["ses_theirs", two_dir.to_string_lossy().as_ref(), now_ms + 9000],
        )
        .unwrap();
        drop(conn);

        let res = chats_in_database(
            &db_path.to_string_lossy(),
            now - 10.0,
            &one_dir.to_string_lossy(),
        );
        assert_eq!(res.len(), 1);
        assert_eq!(res[0].1, "ses_mine");

        let bad_db = tmp.path().join("chats/bad.db");
        fs::write(&bad_db, "not a sqlite database").unwrap();
        assert!(chats_in_database(&bad_db.to_string_lossy(), now - 10.0, &one_dir.to_string_lossy()).is_empty());
    }

    #[test]
    fn shells_grouped_by_window_uses() {
        let windows = vec![
            [("uses".to_string(), "100 250 ".to_string())].into_iter().collect(),
            [("uses".to_string(), "200 290".to_string())].into_iter().collect(),
        ];
        let starts = |pid: u32| match pid {
            1 => 100.0,
            2 => 200.0,
            3 => 150.0,
            4 => 260.0,
            5 => 300.0,
            _ => 0.0,
        };
        assert_eq!(
            shells_by_window(&windows, &[1, 2, 3, 4, 5], &starts),
            vec![vec![1, 3, 4], vec![2, 5]]
        );
    }

    #[test]
    fn kitty_splits_and_hostile_tabs_safe() {
        let tmp = TempDir::new().unwrap();
        let mut paths = test_paths(tmp.path());
        paths.runtime = tmp.path().join("run");
        let folder = tmp.path().join("tabs/a b");
        fs::create_dir_all(&folder).unwrap();
        fs::create_dir_all(&paths.runtime).unwrap();

        let mut entries = BTreeMap::new();
        let mut k_keys = BTreeMap::new();
        k_keys.insert("Exec".to_string(), "kitty".to_string());
        k_keys.insert("Categories".to_string(), "TerminalEmulator;".to_string());
        entries.insert(
            "kitty".to_string(),
            Entry {
                id: "kitty".to_string(),
                keys: k_keys,
                new_window: String::new(),
            },
        );
        let mut extras = Extras::default();
        extras.programs.insert("btop".to_string(), serde_json::Map::new());

        let tabs = json!([
            {
                "layout": "splits",
                "splits": {"one": 1, "two": {"one": 2, "two": 3, "across": false, "share": 0.5}, "across": true, "share": 0.7},
                "panes": [
                    {"id": 1, "folder": folder},
                    {"id": 2, "folder": folder, "program": "btop"},
                    {"id": 3, "folder": folder, "program": "evil", "active": true}
                ]
            },
            {
                "layout": "fat\nlaunch evil",
                "active": true,
                "panes": [{"id": 4, "folder": format!("{}\nlaunch evil", folder.display())}]
            }
        ]);
        let mut w = BTreeMap::new();
        w.insert("class".to_string(), "kitty".to_string());
        w.insert("address".to_string(), "0x1".to_string());
        w.insert("folder".to_string(), folder.to_string_lossy().into_owned());
        w.insert("tabs".to_string(), tabs.to_string());
        let app = App::from_window(&w, None, &paths, &extras, &BTreeMap::new(), &entries);
        let cmd = app.command(&entries);
        assert_eq!(&cmd[..2], &["kitty", "--session"]);
        let text = fs::read_to_string(&cmd[2]).unwrap();
        assert!(text.contains("vsplit --bias=30 --var reynard_pane=2"), "{text}");
        assert!(text.contains("hsplit --bias=50 --var reynard_pane=3"), "{text}");
        assert!(!text.contains("evil"), "{text}");
        assert!(text.ends_with("focus_tab 1\n"), "{text}");

        // Hostile / malformed tabs always fall back cleanly to plain launch.
        let deep = format!(
            "[{{\"panes\":[{{\"id\":1}}],\"splits\":{}1{}}}]",
            "{\"two\":1,\"one\":".repeat(100),
            "}".repeat(100)
        );
        for bad in ["{", "[]", "[1]", r#"[{"panes":[]}]"#, &deep] {
            let mut bw = BTreeMap::new();
            bw.insert("class".to_string(), "kitty".to_string());
            bw.insert("address".to_string(), "0x1".to_string());
            bw.insert("folder".to_string(), folder.to_string_lossy().into_owned());
            bw.insert("tabs".to_string(), bad.to_string());
            let bapp = App::from_window(&bw, None, &paths, &extras, &BTreeMap::new(), &entries);
            assert!(bapp.command(&entries).join(" ").contains("kitty"), "bad={bad}");
        }
    }

    #[test]
    fn forget_commands_preserves_mtime_and_other_fields() {
        let tmp = TempDir::new().unwrap();
        let paths = test_paths(tmp.path());
        fs::create_dir_all(&paths.saved).unwrap();
        let kept = paths.saved.join("Kept");
        let tabs = json!([{"panes": [{"id": 1, "command": "serve\0--port\080", "dared": "sudo\0secret"}]}]).to_string();
        let mut f = BTreeMap::new();
        f.insert("address".to_string(), "0x1".to_string());
        f.insert("class".to_string(), "kitty".to_string());
        f.insert("command".to_string(), "serve\0--port\080".to_string());
        f.insert("dared".to_string(), "sudo\0secret".to_string());
        f.insert("tabs".to_string(), tabs);
        write_session(&kept, &[("window".to_string(), f)], false).unwrap();
        restore_mtime(&kept, (1000, 0, 1000, 0));

        paths.forget_commands(&["dared"]);
        let mid = fs::read_to_string(&kept).unwrap();
        assert!(!mid.contains("secret") && mid.contains("serve"), "{mid}");
        assert_eq!(file_mtime_secs(&kept) as i64, 1000);

        paths.forget_commands(&["command", "dared"]);
        let after = fs::read_to_string(&kept).unwrap();
        assert!(!after.contains("serve") && after.contains("class=kitty") && after.contains("panes"), "{after}");
        assert_eq!(file_mtime_secs(&kept) as i64, 1000);
    }
}
