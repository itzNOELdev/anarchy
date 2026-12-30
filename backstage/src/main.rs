//! Backstage: what every app may use. Apps nobody looks at wait backstage, and any app can
//! have cores and limits of its own.

mod bus;
mod cores;
mod held;
mod unit;

use anyhow::{Result, bail};
use bus::{Bus, Limits};
use cores::{Cores, write_list};
use held::Held;
use unit::Unit;

const HELP: &str = "\
Usage: backstage <command>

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
    let own = unit::of_process(std::process::id()).unwrap_or_default();
    let session = own.split_once(".service/").map(|(user, _)| format!("{user}.service/app.slice")).unwrap_or_default();
    let group = Unit::open(&session);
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
