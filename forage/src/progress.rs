use std::env;
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::os::fd::OwnedFd;
use std::os::unix::fs::DirBuilderExt;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::path::PathBuf;
use std::process::{self, Command, Stdio};
use std::sync::LazyLock;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use glob::Pattern;
use regex::Regex;
use rustix::event::{PollFd, PollFlags, poll};
use rustix::fs::{FlockOperation, OFlags, fcntl_getfl, fcntl_setfl, flock};
use rustix::process::{Pid, PidfdFlags, Signal, kill_process_group, pidfd_open};
use rustix::pty::{OpenptFlags, grantpt, ioctl_tiocgptpeer, openpt, unlockpt};
use rustix::termios::{Winsize, tcsetwinsize};
use signal_hook::consts::SIGTERM;
use signal_hook::low_level::pipe as sig_pipe;
use tempfile::NamedTempFile;

const GLYPH_INSTALL: &str = "\u{f01da}";
const GLYPH_REMOVE: &str = "\u{f05e8}";
const GLYPH_DONE: &str = "\u{f012c}";
const GLYPH_FAILED: &str = "\u{f0026}";
const GLYPH_SWITCH: &str = "\u{f07c0}";

const IN_ITS_OWN_SCOPE: &[&str] = &["setsid", "uwsm-app", "-p", "OOMPolicy=continue", "--"];
const UPDATE_INTERVAL: Duration = Duration::from_millis(250);
const SPEED_INTERVAL: Duration = Duration::from_secs(1);

mod parser;
pub use parser::{LineReader, Progress, shown_size, shown_speed};
static ERROR_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)error: .*").unwrap());
static ID_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^[A-Za-z0-9_][A-Za-z0-9._-]*$").unwrap());
static ICON_SIZE_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"/(\d+)x\d+/").unwrap());

fn tr(key: &str, args: &[&str]) -> String {
    Command::new("reynard-i18n")
        .arg(key)
        .args(args)
        .stdin(Stdio::null())
        .output()
        .map(|o| {
            let s = String::from_utf8_lossy(&o.stdout).trim().to_string();
            if s.is_empty() { key.to_string() } else { s }
        })
        .unwrap_or_else(|_| key.to_string())
}

fn notification_server() -> String {
    Command::new("busctl")
        .args([
            "--user",
            "call",
            "org.freedesktop.DBus",
            "/org/freedesktop/DBus",
            "org.freedesktop.DBus",
            "GetNameOwner",
            "s",
            "org.freedesktop.Notifications",
        ])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_default()
}

struct Toast {
    id: String,
    server: String,
}

impl Toast {
    fn new() -> Self {
        Self {
            id: String::new(),
            server: String::new(),
        }
    }

    fn show(&mut self, args: &[&str]) {
        if !self.id.is_empty() && notification_server() != self.server {
            self.id.clear();
        }
        let mut cmd = Command::new("reynard-notification-send");
        cmd.arg("-p");
        if !self.id.is_empty() {
            cmd.args(["-r", &self.id]);
        }
        cmd.args(args).stdin(Stdio::null()).stderr(Stdio::null());
        if let Ok(out) = cmd.output() {
            let shown = String::from_utf8_lossy(&out.stdout).trim().to_string();
            if self.id.is_empty() && !shown.is_empty() && shown.bytes().all(|b| b.is_ascii_digit())
            {
                self.id = shown;
                self.server = notification_server();
            }
        }
    }

    fn close(&self) {
        if !self.id.is_empty() && !self.server.is_empty() && notification_server() == self.server {
            let _ = Command::new("reynard-shell")
                .args(["-q", "notifications", "dismissId", &self.id])
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
    }
}

fn state_dir() -> io::Result<PathBuf> {
    let home = env::var("HOME").unwrap_or_default();
    let base = env::var("XDG_STATE_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| format!("{home}/.local/state"));
    let path = PathBuf::from(base).join("reynard/installs");
    if !path.exists() {
        let mut builder = fs::DirBuilder::new();
        builder.recursive(true).mode(0o700);
        builder.create(&path)?;
    }
    Ok(path)
}

fn format_timestamp() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    // Compact UTC timestamp without needing chrono.
    let days = secs / 86400;
    let rem = secs % 86400;
    let h = rem / 3600;
    let m = (rem % 3600) / 60;
    let s = rem % 60;
    let (y, mo, d) = civil_from_days(days as i64);
    format!("{y:04}{mo:02}{d:02}-{h:02}{m:02}{s:02}")
}

fn civil_from_days(z: i64) -> (i64, u32, u32) {
    let z = z + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = (z - era * 146097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = yoe as i64 + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let m = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
    (y + if m <= 2 { 1 } else { 0 }, m, d)
}

use crate::catalog::{CatalogEntry, is_flatpak_app_id, load_catalog};

fn catalog_entry(id: &str, fallback_name: Option<&str>) -> Option<CatalogEntry> {
    load_catalog()
        .ok()?
        .into_iter()
        .find(|entry| entry.id == id)
        .or_else(|| {
            fallback_name
                .filter(|_| is_flatpak_app_id(id))
                .map(|name| CatalogEntry::flatpak_fallback(id, Some(name)))
        })
}

fn leftover_data_size(software_id: &str) -> Option<(String, &'static str)> {
    let out = Command::new("reynard-software")
        .args(["data", software_id])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()?;
    let paths: Vec<String> = String::from_utf8_lossy(&out.stdout)
        .lines()
        .filter(|l| !l.is_empty())
        .map(|l| l.to_string())
        .collect();
    if paths.is_empty() {
        return None;
    }
    let uses_volume = paths
        .iter()
        .any(|p| p.contains("/containers/storage/volumes/"));
    let mut cmd = if uses_volume {
        let mut c = Command::new("podman");
        c.args(["unshare", "du", "-sbc", "--"]);
        c
    } else {
        let mut c = Command::new("du");
        c.args(["-sbc", "--"]);
        c
    };
    cmd.args(&paths).stdin(Stdio::null()).stderr(Stdio::null());
    let sizes = cmd.output().ok()?;
    let total = String::from_utf8_lossy(&sizes.stdout)
        .lines()
        .last()
        .and_then(|l| l.split('\t').next())
        .and_then(|n| n.parse::<f64>().ok())
        .unwrap_or(0.0);
    Some(shown_size(total))
}

fn flatpak_icon(app_id: &str) -> String {
    let home = env::var("HOME").unwrap_or_default();
    let data = env::var("XDG_DATA_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| format!("{home}/.local/share"));
    let escaped_data = Pattern::escape(&data);
    let escaped_app = Pattern::escape(app_id);
    let pat = format!("{escaped_data}/flatpak/exports/share/icons/hicolor/*/apps/{escaped_app}.*");
    let mut best_rank = -1i64;
    let mut best = String::new();
    if let Ok(entries) = glob::glob(&pat) {
        for entry in entries.flatten() {
            let s = entry.to_string_lossy().into_owned();
            let rank = if s.ends_with(".svg") {
                10_000
            } else {
                ICON_SIZE_RE
                    .captures(&s)
                    .and_then(|c| c.get(1))
                    .and_then(|m| m.as_str().parse::<i64>().ok())
                    .unwrap_or(0)
            };
            if rank > best_rank {
                best_rank = rank;
                best = s;
            }
        }
    }
    best
}

fn open_pty_pair() -> io::Result<(OwnedFd, OwnedFd)> {
    let master = openpt(OpenptFlags::RDWR | OpenptFlags::NOCTTY | OpenptFlags::CLOEXEC)?;
    grantpt(&master)?;
    unlockpt(&master)?;
    let slave = ioctl_tiocgptpeer(
        &master,
        OpenptFlags::RDWR | OpenptFlags::NOCTTY | OpenptFlags::CLOEXEC,
    )?;
    let ws = Winsize {
        ws_row: 24,
        ws_col: 120,
        ws_xpixel: 0,
        ws_ypixel: 0,
    };
    let _ = tcsetwinsize(&slave, ws);
    Ok((master, slave))
}

fn set_nonblock(fd: &OwnedFd) -> io::Result<()> {
    let flags = fcntl_getfl(fd)?;
    fcntl_setfl(fd, flags | OFlags::NONBLOCK)?;
    Ok(())
}

enum FollowOutcome {
    Exited(i32),
    Cancelled,
}

// flock cannot be polled. Only a queued job needs a waiter, so SIGTERM can
// still dismiss its notification without starting the installer.
fn wait_for_lock(lock: &File, cancel: &UnixStream) -> io::Result<bool> {
    let file = lock.try_clone()?;
    let (ready, sender) = UnixStream::pair()?;
    let waiter = std::thread::spawn(move || {
        let result = flock(&file, FlockOperation::LockExclusive);
        drop(sender);
        result
    });
    let mut fds = [
        PollFd::new(cancel, PollFlags::IN),
        PollFd::new(&ready, PollFlags::IN),
    ];
    loop {
        match poll(&mut fds, None) {
            Err(rustix::io::Errno::INTR) => continue,
            Err(e) => return Err(e.into()),
            Ok(_) => break,
        }
    }
    if !fds[0].revents().is_empty() {
        return Ok(false);
    }
    waiter
        .join()
        .map_err(|_| io::Error::other("lock waiter failed"))??;
    Ok(true)
}

fn follow(
    command: &[&str],
    note_path: &str,
    sig_rx: &mut UnixStream,
    mut on_line: impl FnMut(&mut Progress, &str),
    mut update: impl FnMut(&Progress) -> Option<Duration>,
) -> io::Result<FollowOutcome> {
    let (master, slave) = open_pty_pair()?;
    let slave_err = slave.try_clone()?;
    let mut child = Command::new(command[0])
        .args(&command[1..])
        .env("REYNARD_SOFTWARE_NOTE", note_path)
        .stdin(Stdio::null())
        .stdout(Stdio::from(slave))
        .stderr(Stdio::from(slave_err))
        .process_group(0)
        .spawn()?;

    set_nonblock(&master)?;
    let mut master_file = File::from(master);
    let raw_pid = child.id() as i32;
    let pid = Pid::from_raw(raw_pid).expect("spawned child has nonzero pid");
    let pidfd = pidfd_open(pid, PidfdFlags::empty())?;

    let mut progress = Progress::default();
    let mut master_open = true;
    let mut reader = LineReader::default();
    let mut buf = [0u8; 65536];
    let mut finished = false;
    let mut cancelled = false;

    while !finished && !cancelled {
        let wait = update(&progress);
        let timeout_ms: Option<rustix::event::Timespec> = wait.map(|d| rustix::event::Timespec {
            tv_sec: d.as_secs() as i64,
            tv_nsec: d.subsec_nanos() as i64,
        });
        let mut fds = Vec::with_capacity(3);
        fds.push(PollFd::new(&pidfd, PollFlags::IN));
        fds.push(PollFd::new(&sig_rx, PollFlags::IN));
        let master_idx = if master_open {
            fds.push(PollFd::new(&master_file, PollFlags::IN));
            Some(fds.len() - 1)
        } else {
            None
        };

        let poll_res = poll(&mut fds, timeout_ms.as_ref());
        if let Err(err) = poll_res {
            if err == rustix::io::Errno::INTR {
                continue;
            }
            return Err(err.into());
        }

        if fds[1].revents().contains(PollFlags::IN) {
            cancelled = true;
            break;
        }
        let pid_ready = fds[0].revents().contains(PollFlags::IN);
        let master_ready = master_idx.is_some_and(|i| !fds[i].revents().is_empty());
        finished = pid_ready;

        if finished || master_ready {
            while master_open {
                match master_file.read(&mut buf) {
                    Ok(0) => {
                        master_open = false;
                        break;
                    }
                    Ok(n) => {
                        for line in reader.feed(&buf[..n]) {
                            on_line(&mut progress, &line);
                        }
                    }
                    Err(e) if e.kind() == io::ErrorKind::WouldBlock => break,
                    Err(e) if e.raw_os_error() == Some(5) => {
                        // EIO when slave side closes on Linux PTY.
                        master_open = false;
                        break;
                    }
                    Err(e) => return Err(e),
                }
            }
        }
    }

    if cancelled {
        let _ = kill_process_group(pid, Signal::TERM);
        let _ = child.wait();
        return Ok(FollowOutcome::Cancelled);
    }

    for line in reader.rest() {
        on_line(&mut progress, &line);
    }
    let status = child.wait()?;
    Ok(FollowOutcome::Exited(status.code().unwrap_or(1)))
}

fn ask(title: &str, options: &[(&str, String, String)]) -> i32 {
    let mut cmd = Command::new("reynard-menu-select");
    cmd.arg(title);
    for (glyph, label, detail) in options {
        cmd.arg(format!("{glyph}\t{label}\t{detail}"));
    }
    cmd.args(["--", "--width", "680"]).stdin(Stdio::null());
    let picked = cmd
        .output()
        .map(|o| {
            String::from_utf8_lossy(&o.stdout)
                .trim_end_matches('\n')
                .to_string()
        })
        .unwrap_or_default();
    if picked.is_empty() {
        return -1;
    }
    options
        .iter()
        .position(|(_, label, detail)| format!("{label}\t{detail}") == picked)
        .map(|i| i as i32)
        .unwrap_or(-1)
}

fn ask_edition(entry: &CatalogEntry, name: &str) -> bool {
    let Some(edition) = entry.edition.as_deref().filter(|s| !s.is_empty()) else {
        return true;
    };
    let current = Command::new("reynard-update-image-current")
        .stdin(Stdio::null())
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_default();
    if current == edition || current == "unknown" || current.is_empty() {
        return true;
    }
    let built_in_key = match edition {
        "gx" => "install.builtInGx",
        "dx" => "install.builtInDx",
        _ => "install.builtInGx",
    };
    let upper = edition.to_uppercase();
    let cur_upper = current.to_uppercase();
    let picked = ask(
        name,
        &[
            (
                GLYPH_SWITCH,
                tr("install.switchEdition", &[&upper]),
                tr(built_in_key, &[name]),
            ),
            (
                GLYPH_INSTALL,
                tr("install.anyway", &[]),
                tr("install.anywayDetail", &[&cur_upper]),
            ),
        ],
    );
    if picked == 0 {
        let _ = Command::new("reynard-launch-floating-terminal-with-presentation")
            .arg(format!("reynard-update-image-switch {edition}"))
            .exec();
        return false;
    }
    picked == 1
}

fn ask_companion(entry: &CatalogEntry, name: &str, self_path: &str) -> bool {
    let Some(companion) = entry.companion.as_deref().filter(|s| !s.is_empty()) else {
        return true;
    };
    let installed = Command::new("reynard-software")
        .args(["detect", companion])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success());
    if installed {
        return true;
    }
    let other_entry = catalog_entry(companion, None);
    let other = other_entry
        .as_ref()
        .map(CatalogEntry::display_name)
        .unwrap_or(companion);
    let picked = ask(
        name,
        &[
            (
                GLYPH_INSTALL,
                tr("install.withCompanion", &[other]),
                tr("install.withCompanionDetail", &[other]),
            ),
            (
                GLYPH_INSTALL,
                tr("install.alone", &[name]),
                tr("install.aloneDetail", &[]),
            ),
        ],
    );
    if picked == 0 {
        let _ = Command::new(IN_ITS_OWN_SCOPE[0])
            .args(&IN_ITS_OWN_SCOPE[1..])
            .args([self_path, "--foreground", "install", companion])
            .spawn();
    }
    picked >= 0
}

fn usage() {
    eprintln!(
        "Usage: reynard-software-progress [--terminal] <install|remove|delete-data> <software-id|flatpak-app-id> [name]"
    );
}

fn title_key(op: &str) -> &'static str {
    match op {
        "install" => "install.title",
        "remove" => "remove.title",
        "delete-data" => "remove.dataTitle",
        _ => "install.title",
    }
}

fn done_key(op: &str) -> &'static str {
    match op {
        "install" => "install.ready",
        "remove" => "remove.done",
        "delete-data" => "remove.dataDone",
        _ => "install.ready",
    }
}

fn failed_key(op: &str) -> &'static str {
    match op {
        "install" => "install.failed",
        "remove" => "remove.failed",
        "delete-data" => "remove.dataFailed",
        _ => "install.failed",
    }
}

pub fn run(args: &[String]) -> i32 {
    let mut idx = 0;
    let foreground = if args.get(idx).map(|s| s.as_str()) == Some("--foreground") {
        idx += 1;
        true
    } else {
        false
    };
    let quiet = if args.get(idx).map(|s| s.as_str()) == Some("--quiet") {
        idx += 1;
        true
    } else {
        false
    };
    let in_terminal = if args.get(idx).map(|s| s.as_str()) == Some("--terminal") {
        idx += 1;
        true
    } else {
        false
    };
    let rest = &args[idx..];
    if (rest.len() != 2 && rest.len() != 3)
        || !matches!(rest[0].as_str(), "install" | "remove" | "delete-data")
        || !ID_RE.is_match(&rest[1])
    {
        usage();
        return 2;
    }

    let operation = rest[0].as_str();
    let software_id = rest[1].as_str();
    let given_name = rest.get(2).map(|s| s.as_str());
    let removing = operation != "install";

    let entry = catalog_entry(software_id, removing.then_some(given_name.unwrap_or("")));
    let Some(entry) = entry else {
        eprintln!("reynard-software-progress: unknown software id '{software_id}'");
        return 1;
    };
    let name = entry.display_name().to_owned();
    let self_path = format!(
        "{}/bin/reynard-software-progress",
        env::var("REYNARD_PATH").expect("REYNARD_PATH")
    );
    let command = ["reynard-software", operation, software_id];
    let terminal_cmd = command.join(" ");

    if !foreground {
        if env::var("SSH_CONNECTION").is_ok_and(|s| !s.is_empty()) {
            let _ = Command::new(command[0]).args(&command[1..]).exec();
            return 127;
        }
        if !removing && !(ask_edition(&entry, &name) && ask_companion(&entry, &name, &self_path)) {
            return 0;
        }
        if in_terminal || (entry.terminal && !removing) {
            let _ = Command::new("reynard-launch-floating-terminal-with-presentation")
                .arg(&terminal_cmd)
                .exec();
            return 127;
        }
        let mut launch = Command::new(IN_ITS_OWN_SCOPE[0]);
        launch
            .args(&IN_ITS_OWN_SCOPE[1..])
            .args([self_path.as_str(), "--foreground"]);
        if quiet {
            launch.arg("--quiet");
        }
        launch.args([operation, software_id]);
        if let Some(gn) = given_name {
            launch.arg(gn);
        }
        let _ = launch.exec();
        return 127;
    }

    let state = match state_dir() {
        Ok(s) => s,
        Err(e) => {
            eprintln!("reynard-software-progress: {e}");
            return 1;
        }
    };
    let log_path = state.join(format!(
        "{operation}-{software_id}-{}-{}.log",
        format_timestamp(),
        process::id()
    ));
    let title = tr(title_key(operation), &[&name]);
    let glyph = if removing {
        GLYPH_REMOVE
    } else {
        GLYPH_INSTALL
    };
    let mut toast = Toast::new();

    let (mut sig_rx, sig_tx) = match UnixStream::pair() {
        Ok(pair) => pair,
        Err(e) => {
            eprintln!("reynard-software-progress: failed to create signal pipe: {e}");
            return 1;
        }
    };
    let _ = sig_rx.set_nonblocking(true);
    let _ = sig_tx.set_nonblocking(true);
    if let Err(e) = sig_pipe::register(SIGTERM, sig_tx) {
        eprintln!("reynard-software-progress: failed to register SIGTERM handler: {e}");
        return 1;
    }

    let lock_file = match OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(state.join(".lock"))
    {
        Ok(f) => f,
        Err(e) => {
            eprintln!("reynard-software-progress: lock failed: {e}");
            return 1;
        }
    };
    if flock(&lock_file, FlockOperation::NonBlockingLockExclusive).is_err() {
        let waiting = tr("install.waiting", &[]);
        if removing {
            toast.show(&[
                "--sticky",
                "--transient",
                "-g",
                glyph,
                &title,
                "--body-text",
                &waiting,
            ]);
        } else {
            toast.show(&[
                "--sticky",
                "--transient",
                "-g",
                glyph,
                "--progress",
                "0",
                &title,
                "--body-text",
                &waiting,
            ]);
        }
        match wait_for_lock(&lock_file, &sig_rx) {
            Ok(true) => (),
            Ok(false) => {
                toast.close();
                return 130;
            }
            Err(e) => {
                toast.close();
                eprintln!("reynard-software-progress: lock failed: {e}");
                return 1;
            }
        }
    }

    let note_file = match NamedTempFile::with_prefix("reynard-software-note-") {
        Ok(f) => f,
        Err(e) => {
            eprintln!("reynard-software-progress: temp note failed: {e}");
            return 1;
        }
    };
    let note_path = note_file.path().to_string_lossy().into_owned();
    let mut log = match File::create(&log_path) {
        Ok(f) => f,
        Err(e) => {
            eprintln!("reynard-software-progress: log failed: {e}");
            return 1;
        }
    };
    let _ = writeln!(log, "$ {}", command.join(" "));
    let _ = log.flush();

    let starting = tr("install.starting", &[]);
    let downloading = tr("install.downloading", &[]);
    let unpacking = tr("install.unpacking", &[]);
    let mut shown: Option<(i32, String)> = None;
    let mut updated: Option<Instant> = None;
    let mut timed: Option<Instant> = None;
    let mut rate = 0.0;
    let mut error = String::new();
    let mut last = String::new();

    let follow_res = follow(
        &command,
        &note_path,
        &mut sig_rx,
        |progress, line| {
            if progress.feed(line) {
                return;
            }
            let _ = writeln!(log, "{line}");
            let _ = log.flush();
            last = line.trim().to_string();
            if let Some(m) = ERROR_RE.find(line) {
                error = m.as_str().to_string();
            }
        },
        |progress| {
            if removing {
                if shown.is_none() {
                    toast.show(&["--sticky", "--transient", "-g", GLYPH_REMOVE, &title]);
                    shown = Some((0, String::new()));
                }
                return None;
            }
            let percent = ((progress.fraction * 100.0) as i32).min(99);
            let body = if !progress.downloading {
                starting.clone()
            } else if progress.fraction >= 1.0 {
                unpacking.clone()
            } else if progress.total > 0.0 {
                let now = Instant::now();
                if rate == 0.0 || timed.is_none_or(|t| now.duration_since(t) >= SPEED_INTERVAL) {
                    rate = progress.rate;
                    timed = Some(now);
                }
                let (sz_num, sz_unit) = shown_size(progress.total);
                if rate > 0.0 {
                    let spd = shown_speed(rate);
                    tr("install.downloadingSpeed", &[&sz_num, sz_unit, &spd])
                } else {
                    tr("install.downloadingSize", &[&sz_num, sz_unit])
                }
            } else {
                downloading.clone()
            };
            if shown
                .as_ref()
                .is_some_and(|(p, b)| *p == percent && *b == body)
            {
                return None;
            }
            if let Some(last_u) = updated {
                let elapsed = Instant::now().duration_since(last_u);
                if elapsed < UPDATE_INTERVAL {
                    return Some(UPDATE_INTERVAL - elapsed);
                }
            }
            let pct_s = percent.to_string();
            toast.show(&[
                "--sticky",
                "--transient",
                "-g",
                GLYPH_INSTALL,
                "--progress",
                &pct_s,
                &title,
                "--body-text",
                &body,
            ]);
            shown = Some((percent, body));
            updated = Some(Instant::now());
            None
        },
    );

    let status = match follow_res {
        Ok(FollowOutcome::Cancelled) => {
            toast.close();
            let _ = fs::remove_file(&log_path);
            return 130;
        }
        Ok(FollowOutcome::Exited(code)) => code,
        Err(e) => {
            let _ = writeln!(log, "{e}");
            error = e.to_string();
            127
        }
    };
    let _ = writeln!(log, "\nExit code {status}");
    drop(log);
    let note = fs::read_to_string(note_file.path())
        .map(|s| s.trim().to_string())
        .unwrap_or_default();
    let reason = if !error.is_empty() { error } else { last };

    if status == 0 {
        let _ = fs::remove_file(&log_path);
        if quiet {
            toast.close();
            return 0;
        }
        if removing {
            let done_title = tr(done_key(operation), &[&name]);
            if operation == "remove"
                && let Some((sz_num, sz_unit)) = leftover_data_size(software_id)
            {
                let body = tr("remove.dataLeft", &[&sz_num, sz_unit]);
                let action = tr("remove.deleteData", &[]);
                let mut args = vec![
                    "-g",
                    GLYPH_DONE,
                    &done_title,
                    "--sticky",
                    "--body-text",
                    &body,
                    "--action",
                    &action,
                    &self_path,
                    "delete-data",
                    software_id,
                ];
                if let Some(gn) = given_name {
                    args.push(gn);
                }
                toast.show(&args);
            } else {
                toast.show(&["-g", GLYPH_DONE, &done_title]);
            }
            return 0;
        }
        let app_id = if entry.manager == "flatpak" {
            entry.primary_ref()
        } else {
            ""
        };
        let icon = if !app_id.is_empty() {
            flatpak_icon(app_id)
        } else {
            String::new()
        };
        let done_title = tr(done_key(operation), &[&name]);
        let mut toast_args: Vec<&str> = vec!["-g", GLYPH_DONE];
        if !icon.is_empty() {
            toast_args.extend(["--image", &icon]);
        }
        toast_args.push(&done_title);
        if !note.is_empty() {
            toast_args.extend(["--body-text", &note]);
        }
        if !app_id.is_empty() {
            toast_args.extend(["--exec", "uwsm-app", "--", "gtk-launch", app_id]);
        }
        toast.show(&toast_args);
    } else if status == 130 {
        let _ = fs::remove_file(&log_path);
        toast.close();
    } else {
        let fail_title = tr(failed_key(operation), &[&name]);
        let clipped: String = reason.chars().take(300).collect();
        let retry_lbl = tr("install.retry", &[]);
        let log_lbl = tr("install.log", &[]);
        let term_lbl = tr("install.terminal", &[]);
        let title_arg = format!("--title={name}");
        let log_str = log_path.to_string_lossy().into_owned();
        let mut toast_args: Vec<&str> = vec![
            "--sticky",
            "-g",
            GLYPH_FAILED,
            &fail_title,
            "--body-text",
            &clipped,
            "--action",
            &retry_lbl,
            &self_path,
            operation,
            software_id,
        ];
        if let Some(gn) = given_name {
            toast_args.push(gn);
        }
        toast_args.extend([
            "--action",
            &log_lbl,
            "reynard-launch-tui",
            &title_arg,
            "less",
            "+G",
            &log_str,
            "--action",
            &term_lbl,
            "reynard-launch-floating-terminal-with-presentation",
            &terminal_cmd,
        ]);
        toast.show(&toast_args);
    }
    status
}
