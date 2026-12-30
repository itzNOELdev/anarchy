//! Backstage: what every app may use. Apps nobody looks at wait backstage, and any app can
//! have cores and limits of its own.

mod apps;
mod bus;
mod cores;
#[cfg(test)]
mod dice;
mod engine;
mod entries;
mod ground;
mod habits;
mod held;
mod hypr;
mod level;
mod power;
mod procs;
mod saved;
mod senses;
mod settings;
mod unit;
mod watch;
mod wire;

use anyhow::{Context, Result, bail};
use bus::Bus;
use cores::{Cores, write_list};
use engine::Engine;
use ground::Computer;
use held::Held;
use serde_json::Value;
use settings::Settings;
use std::os::unix::net::UnixDatagram;
use std::sync::mpsc::{RecvTimeoutError, channel};
use std::time::{Duration, Instant};
use unit::Unit;
use watch::Event;

const HELP: &str = "\
Usage: backstage <command>

What every app may use, and what happens to the ones nobody can see.

  status [--json]          Every app: how it runs, why, and what it uses
  wake [app|all]           Bring it back, and leave it alone for five minutes
  now <app>                Pause it until it is looked at
  go <app>                 Bring it back and show it
  full <app>               Always at full speed
  allow <app>              Not any more
  limit <app> [--hidden leave|slow|slow-pause|pause|none] [--cores fast|slow|0-7|any]
              [--priority low|high|normal] [--processor 25%|none] [--memory 2G|none] [--once]
  rules [--json]           Every app that was given something of its own
  reset <app>              Like every other app again
  park <fast|slow|0-7|none>  Cores no app may use
  pause [minutes]          Leave every app alone, for so long or until resume
  resume
  on, off, toggle
  set [setting [value]]    Change a setting, show it, or show them all
  forget [app]             What was learned about it, or about all, and what was saved
  check                    What works on this computer
  measure [seconds]        What every app really uses in that time
  recover                  Let go of everything a helper that was killed left behind
  hold <name> [--app <app>] -- <command>
                           Make way for one app for as long as the command runs
  watch [--full]           A line of JSON whenever something changes
  run                      The helper itself

An app is called by its name or its class. One of several is app#2, the one on workspace 3
is app@3, all of them there are @3, and the one in use is active.
";

/// Everything the user starts is under it, and nothing the desktop is made of.
fn slice() -> String {
    std::env::var("ANARCHY_BACKSTAGE_SLICE").unwrap_or_else(|_| {
        let uid = unsafe { libc::getuid() };
        format!("user.slice/user-{uid}.slice/user@{uid}.service/app.slice")
    })
}

fn engine() -> Result<Engine<Computer>> {
    let held = Held::open(held::folder()?.join("held.json"))?;
    Ok(Engine::new(Computer::new(slice()), Settings::read(), Cores::read(), slice(), held, &settings::state()))
}

/// Keeps a second helper from starting beside this one.
fn only_one() -> Result<std::fs::File> {
    let lock = std::fs::File::create(held::folder()?.join("lock"))?;
    if unsafe { libc::flock(std::os::fd::AsRawFd::as_raw_fd(&lock), libc::LOCK_EX | libc::LOCK_NB) } != 0 {
        bail!("Backstage runs already");
    }
    Ok(lock)
}

fn notify(text: &str) {
    if let Ok(path) = std::env::var("NOTIFY_SOCKET")
        && let Ok(socket) = UnixDatagram::unbound()
    {
        use std::os::linux::net::SocketAddrExt;
        let address = match path.strip_prefix('@') {
            Some(name) => std::os::unix::net::SocketAddr::from_abstract_name(name),
            None => std::os::unix::net::SocketAddr::from_pathname(&path),
        };
        let _ = address.and_then(|address| socket.send_to_addr(text.as_bytes(), &address));
    }
}

/// While something is paused, systemd ends a helper that is silent this long, and lets go
/// of everything.
const WATCHDOG: u64 = 15;

fn run() -> Result<()> {
    let (tell, heard) = channel();
    watch::stopping(tell.clone());
    let _lock = only_one()?;
    let mut engine = engine()?;
    engine.hurry = std::env::var("ANARCHY_BACKSTAGE_HURRY").ok().and_then(|text| text.parse().ok()).unwrap_or(1.0);
    for path in engine.recover()? {
        eprintln!("still held from before: {path}");
    }
    let (set_idle, idle) = channel();
    wire::serve(tell.clone())?;
    watch::desktop(tell.clone());
    watch::media(tell.clone());
    watch::power(tell.clone());
    watch::units(tell.clone(), slice());
    watch::settings(tell.clone());
    watch::input(tell, idle);
    notify("READY=1");
    let start = Instant::now();
    let now = || start.elapsed().as_secs_f64();
    let mut watched = false;
    loop {
        let next = engine.settle(now());
        let _ = set_idle.send((engine.settings.number("idleAfter") / engine.hurry).max(1.0) as u32);
        let held = engine.anything_held();
        if held || watched {
            notify(&format!("WATCHDOG=1\nWATCHDOG_USEC={}", if held { WATCHDOG * 1_000_000 } else { u64::MAX }));
            watched = held;
        }
        let mut wait = (next - now()).clamp(0.0, 3600.0);
        if held {
            wait = wait.min(WATCHDOG as f64 / 3.0);
        }
        let mut event = match heard.recv_timeout(Duration::from_secs_f64(wait)) {
            Ok(event) => Some(event),
            Err(RecvTimeoutError::Timeout) => None,
            Err(problem) => return Err(problem.into()),
        };
        while let Some(this) = event {
            if matches!(this, Event::Stop) {
                notify("STOPPING=1");
                let clean = engine.let_go(now());
                let _ = std::fs::remove_file(held::folder()?.join("socket"));
                if !clean {
                    bail!("some of it is still held");
                }
                return Ok(());
            }
            engine.hear(this, now());
            event = heard.try_recv().ok();
        }
    }
}

fn recover() -> Result<()> {
    // The running helper minds what it holds itself.
    let _lock = only_one()?;
    let stuck = engine()?.recover()?;
    if !stuck.is_empty() {
        bail!("still held: {}", stuck.join(", "));
    }
    println!("Nothing is held");
    Ok(())
}

fn check() {
    let cores = Cores::read();
    let fast = cores.all.iter().filter(|core| core.fast).count();
    if cores.mixed() {
        let named = |what| write_list(&cores.named(what).unwrap_or_default());
        let kind = if cores.by_cache { "with more cache" } else { "fast" };
        println!(
            "Cores       {fast} {kind} ({}), {} slower ({})",
            named("fast"),
            cores.all.len() - fast,
            named("slow")
        );
    } else {
        println!("Cores       {fast} of one kind; slowed apps only come after others");
    }
    let group = Unit::open(&slice());
    let has = |what: &str| {
        group
            .as_ref()
            .is_ok_and(|g| g.read("cgroup.controllers").unwrap_or_default().split_whitespace().any(|c| c == what))
    };
    let say = |ok: bool| if ok { "yes" } else { "no" };
    println!("Pausing     {}", say(group.as_ref().is_ok_and(|g| g.read("cgroup.freeze").is_ok())));
    println!("Choosing    {}", say(has("cpuset")));
    println!("Processor   {}", say(has("cpu")));
    println!("Memory      {}", say(has("memory")));
    println!("systemd     {}", say(Bus::user().is_ok()));
    println!("Hyprland    {}", say(hypr::Look::take().is_ok()));
    println!("Helper      {}", if wire::Line::open().is_ok() { "running" } else { "not running" });
}

/// What the reasons mean, for people.
fn reason(why: &str) -> String {
    let (why, which) = why.split_once(':').unwrap_or((why, ""));
    match why {
        "shown" => "on screen",
        "leaving" => "just hidden",
        "slowed" => "hidden",
        "paused" => "hidden for long",
        "hand" => "paused by hand",
        "woken" => "woken a moment ago",
        "full" => "always at full speed",
        "left" => "hidden apps are left alone",
        "outside" => "not in a unit of its own",
        "off" => "Backstage is off, or resting",
        "shared" => "something else runs in it too",
        "sound" => "plays sound",
        "microphone" => "uses the microphone",
        "camera" => "uses the camera",
        "sharing" => "sees the screen",
        "serving" if which.is_empty() => "other apps use it",
        "serving" => return format!("{which} runs in it"),
        "server" => "a server runs in it",
        "command" | "agent" => return format!("{which} is at work in it"),
        "working" => "something works in it",
        "copied" => "holds what was copied",
        "asked" => "asked the computer to stay awake",
        "downloads" => "moves a lot of data",
        other => other,
    }
    .to_owned()
}

fn status(json: bool) -> Result<()> {
    let mut line = wire::Line::open()?;
    line.say(&serde_json::json!({ "do": ["status"] }))?;
    let mut now = line.next()?;
    // How busy something is takes two looks.
    std::thread::sleep(Duration::from_millis(500));
    line.say(&serde_json::json!({ "do": ["status"] }))?;
    now = line.next().unwrap_or(now);
    if json {
        println!("{}", serde_json::to_string_pretty(&now)?);
        return Ok(());
    }
    if now["on"] == false {
        println!("Backstage is off");
    } else if now["resting"] == true {
        println!("Backstage leaves every app alone for now");
    }
    for app in now["apps"].as_array().into_iter().flatten() {
        let text = |name: &str| app[name].as_str().unwrap_or_default().to_owned();
        let mut name = text("name");
        if app["copies"].as_u64() > Some(1) {
            name = format!("{name}#{}", app["copy"]);
        }
        let due =
            app["due"].as_u64().map(|due| format!(", pauses in {}:{:02}", due / 60, due % 60)).unwrap_or_default();
        let level = match text("level").as_str() {
            "slowed" => "slowed down",
            "paused" => "paused",
            _ => "running",
        };
        let memory = app["memory"].as_u64().unwrap_or(0) >> 20;
        let processor = app["processor"].as_f64().unwrap_or(0.0);
        println!("{name:28} {level:12} {processor:>6.1}% {memory:>6} MB  {}{due}", reason(&text("why")));
        if let Some(problem) = app["problem"].as_str() {
            println!("  went wrong: {problem}");
        }
    }
    Ok(())
}

/// Read from the file, so it works with nothing running.
fn rules(json: bool) {
    let mut entries = entries::Entries::default();
    let mut all = Vec::new();
    for (name, mut rule) in Settings::read().ruled() {
        let entry = entries.find(&name).unwrap_or_default();
        rule["app"] = Value::String(name.clone());
        rule["name"] = Value::String(if entry.name.is_empty() { name } else { entry.name });
        rule["icon"] = Value::String(entry.icon);
        all.push(rule);
    }
    if json {
        println!("{}", Value::Array(all));
        return;
    }
    for rule in all {
        let said = ["hidden", "cores", "priority", "processor", "memory"]
            .iter()
            .filter_map(|what| Some(format!("{what} {}", rule[*what].as_str()?)))
            .collect::<Vec<_>>();
        println!("{:28} {}", rule["name"].as_str().unwrap_or_default(), said.join(", "));
    }
}

fn measure(seconds: f64) -> Result<()> {
    let (look, processes, mut entries) = (hypr::Look::take()?, procs::Processes::read(), entries::Entries::default());
    let apps = apps::group(&look.windows, &processes, &slice());
    let used = |app: &apps::App| {
        app.units.iter().filter_map(|unit| Unit::open(unit).ok()).map(|unit| unit.used()).sum::<u64>()
    };
    let before: Vec<u64> = apps.iter().map(&used).collect();
    let start = Instant::now();
    std::thread::sleep(Duration::from_secs_f64(seconds));
    let took = start.elapsed().as_secs_f64();
    for (app, before) in apps.iter().zip(before) {
        let name = entries.find(&app.class).map_or(app.class.clone(), |entry| entry.name);
        println!("{name:28} {:>7.2}% of a core", used(app).saturating_sub(before) as f64 / took / 1e4);
    }
    Ok(())
}

fn hold(args: &[String]) -> Result<i32> {
    let at = args.iter().position(|word| word == "--").context("say which command after --")?;
    let (own, command) = (&args[..at], &args[at + 1..]);
    let name = own.first().context("say what it is for")?;
    let app = own.iter().position(|word| word == "--app").and_then(|at| own.get(at + 1)).cloned().unwrap_or_default();
    let mut line = wire::Line::open()?;
    line.say(&serde_json::json!({ "hold": name, "app": app }))?;
    line.next()?;
    let (program, rest) = command.split_first().context("say which command after --")?;
    let came = std::process::Command::new(program).args(rest).status().with_context(|| program.clone())?;
    Ok(came.code().unwrap_or(1))
}

fn watching(full: bool) -> Result<()> {
    let mut line = wire::Line::open()?;
    line.say(&serde_json::json!({ "watch": if full { "full" } else { "brief" } }))?;
    loop {
        println!("{}", line.next()?);
    }
}

fn command(args: &[String]) -> Result<i32> {
    let words: Vec<&str> = args.iter().map(String::as_str).collect();
    match words.as_slice() {
        [] | ["help" | "--help" | "-h"] => print!("{HELP}"),
        ["run"] => run()?,
        ["recover"] => recover()?,
        ["check"] => check(),
        ["status"] => status(false)?,
        ["status", "--json"] => status(true)?,
        ["measure"] => measure(5.0)?,
        ["measure", seconds] => {
            measure(seconds.parse().ok().filter(|s| (0.1..=3600.0).contains(s)).context("say how many seconds")?)?
        }
        ["watch"] => watching(false)?,
        ["watch", "--full"] => watching(true)?,
        ["hold", ..] => return hold(&args[1..]),
        ["set"] => {
            let all = Settings::read().all();
            for (name, value) in all.as_object().into_iter().flatten().filter(|(name, _)| *name != "apps") {
                println!("{name:16} {}", value.as_str().filter(|value| !value.is_empty()).unwrap_or("none"));
            }
        }
        ["set", name] => {
            let all = Settings::read().all();
            println!(
                "{}",
                all.get(*name).and_then(Value::as_str).with_context(|| format!("there is no setting {name}"))?
            );
        }
        ["rules"] | ["rules", "--json"] => rules(words.len() == 2),
        _ => {
            if let Some(said) = wire::ask(args)?.get("said").and_then(Value::as_str) {
                println!("{said}");
            }
        }
    }
    Ok(0)
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    std::process::exit(command(&args).unwrap_or_else(|problem| {
        eprintln!("backstage: {problem:#}");
        1
    }));
}
