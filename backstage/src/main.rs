//! Backstage: what every app may use. Apps nobody looks at wait backstage, and any app can
//! have cores and limits of its own.

mod apps;
mod bus;
mod cores;
mod entries;
mod held;
mod hypr;
mod level;
mod procs;
mod senses;
mod settings;
mod unit;

use anyhow::{Result, bail};
use bus::{Bus, Limits};
use cores::{Cores, write_list};
use held::Held;
use unit::Unit;

const HELP: &str = "\
Usage: backstage <command>

  apps       The apps that have a window, and the units they run in
  check      What works on this computer
  recover    Let go of everything a helper that was killed left frozen or limited
";

fn list() -> Result<Held> {
    Held::open(held::folder()?.join("held.json"))
}

fn recover() -> Result<()> {
    let mut held = list()?;
    if held.is_empty() {
        println!("Nothing is held");
        return Ok(());
    }
    let bus = Bus::user();
    let came = held.recover(Unit::open, |name| match &bus {
        Ok(bus) => bus.limit(name, &Limits::default()),
        Err(problem) => bail!("{problem}"),
    })?;
    for path in &came.let_go {
        println!("Let go: {path}");
    }
    if !came.stuck.is_empty() {
        bail!("still held: {}", came.stuck.join(", "));
    }
    Ok(())
}

fn list_apps() -> Result<()> {
    let (look, processes, mut entries) = (hypr::Look::take()?, procs::Processes::read(), entries::Entries::default());
    for app in apps::group(&look.windows, &processes, &slice()?) {
        let name = entries.find(&app.class).map_or(app.class.clone(), |entry| entry.name);
        let seen = if app.shown() { "on screen" } else { "hidden" };
        println!(
            "{name}: {} windows, {seen}{}",
            app.windows.len(),
            if app.shared { ", something else runs in it" } else { "" }
        );
        for unit in &app.units {
            println!("  {}", unit.rsplit('/').next().unwrap_or_default());
        }
    }
    Ok(())
}

/// Everything the user starts is under it, and nothing the desktop is made of.
fn slice() -> Result<String> {
    if let Ok(slice) = std::env::var("ANARCHY_BACKSTAGE_SLICE") {
        return Ok(slice);
    }
    let uid = unsafe { libc::getuid() };
    Ok(format!("user.slice/user-{uid}.slice/user@{uid}.service/app.slice"))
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
    let group = slice().and_then(|slice| Unit::open(&slice));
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
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let came = match args.first().map(String::as_str) {
        Some("check") => {
            check();
            Ok(())
        }
        Some("apps") => list_apps(),
        Some("recover") => recover(),
        None | Some("help" | "--help" | "-h") => {
            print!("{HELP}");
            Ok(())
        }
        Some(other) => Err(anyhow::anyhow!("there is no command {other}\n\n{HELP}")),
    };
    if let Err(problem) = came {
        eprintln!("backstage: {problem:#}");
        std::process::exit(1);
    }
}
