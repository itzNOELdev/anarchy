//! Everything the engine does to the computer, and asks of it. The tests put another
//! computer in its place.

use crate::apps::App;
use crate::bus::{Bus, Limits};
use crate::held::is_gone;
use crate::hypr::{self, Look};
use crate::level::Busy;
use crate::power::Reading;
use crate::procs::Processes;
use crate::senses::Senses;
use crate::settings::Settings;
use crate::unit::{self, Unit};
use crate::watch::Media;
use anyhow::{Context, Result, bail};
use std::collections::HashMap;
use std::process::{Command, Stdio};

/// What there is of a unit.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum There {
    Is(u64),
    Gone,
    /// It couldn't be found out, which is no proof of either.
    Unknown,
}

pub trait Ground {
    fn look(&mut self) -> Result<Look>;
    fn processes(&mut self) -> Processes;
    /// Every unit apps run in.
    fn units(&mut self) -> Vec<String>;
    fn unit(&mut self, path: &str) -> There;
    /// Only if it is still this one. Fine only once it is seen to be so.
    fn freeze(&mut self, path: &str, inode: u64, on: bool) -> Result<()>;
    fn limit(&mut self, path: &str, inode: u64, limits: &Limits) -> Result<()>;
    fn used(&mut self, path: &str) -> u64;
    fn memory(&mut self, path: &str) -> u64;
    fn starved(&mut self, path: &str) -> f64;
    /// Soon: it takes a while, and nobody waits for it.
    fn reclaim(&mut self, path: &str, bytes: u64);
    /// How long each thread was busy, and how long it was there, since the start.
    fn loads(&mut self) -> HashMap<u32, (u64, u64)>;
    /// Seconds since 1970.
    fn clock(&mut self) -> u64;
    fn reading(&mut self) -> Reading;
    /// Whether memory is running short.
    fn short(&mut self) -> bool;
    /// All the memory there is, in bytes.
    fn all_memory(&mut self) -> u64;
    fn check(
        &mut self,
        app: &App,
        settings: &Settings,
        media: &Media,
        copied: Option<&str>,
        thorough: bool,
        now: f64,
    ) -> Vec<Busy>;
    fn patience(&mut self) -> Option<f64>;
    fn go_to(&mut self, address: &str) -> Result<()>;
    fn stop(&mut self, unit: &str) -> Result<()>;
    /// Tells the user something, with a button that runs a command.
    fn tell(&mut self, title: &str, text: &str, button: &str, command: &[&str]);
}

pub struct Computer {
    slice: String,
    bus: Option<Bus>,
    units: HashMap<String, Unit>,
    senses: Senses,
}

impl Computer {
    pub fn new(slice: String) -> Self {
        Self { slice, bus: None, units: HashMap::new(), senses: Senses::default() }
    }

    fn open(&mut self, path: &str) -> Result<&Unit> {
        // One that ended keeps its open folder, so whether it is still there is asked by name.
        let now = Unit::open(path);
        match (self.units.get(path), now) {
            (_, Err(problem)) => {
                if is_gone(&problem) {
                    self.units.remove(path);
                }
                return Err(problem);
            }
            (Some(known), Ok(now)) if known.inode == now.inode => {}
            (_, Ok(now)) => {
                self.units.insert(path.to_owned(), now);
            }
        }
        Ok(&self.units[path])
    }

    fn exact(&mut self, path: &str, inode: u64) -> Result<&Unit> {
        let unit = self.open(path)?;
        if unit.inode != inode {
            bail!("{path} is another one now");
        }
        Ok(unit)
    }
}

impl Ground for Computer {
    fn look(&mut self) -> Result<Look> {
        Look::take()
    }

    fn processes(&mut self) -> Processes {
        Processes::read()
    }

    fn units(&mut self) -> Vec<String> {
        unit::under(&self.slice)
    }

    fn unit(&mut self, path: &str) -> There {
        match self.open(path) {
            Ok(unit) => There::Is(unit.inode),
            Err(problem) if is_gone(&problem) => There::Gone,
            Err(_) => There::Unknown,
        }
    }

    fn freeze(&mut self, path: &str, inode: u64, on: bool) -> Result<()> {
        let unit = self.exact(path, inode)?;
        if on {
            unit.freeze()?
        } else {
            unit.thaw()?
        }
        if unit.is_held() != on {
            bail!("{path} did not take it");
        }
        Ok(())
    }

    fn limit(&mut self, path: &str, inode: u64, limits: &Limits) -> Result<()> {
        let name = self.exact(path, inode)?.name().to_owned();
        if self.bus.is_none() {
            self.bus = Some(Bus::user()?);
        }
        let came = self.bus.as_ref().context("no D-Bus")?.limit(&name, limits);
        if came.is_err() {
            // The connection itself may be what is broken.
            self.bus = None;
        }
        came
    }

    fn used(&mut self, path: &str) -> u64 {
        self.open(path).map_or(0, Unit::used)
    }

    fn memory(&mut self, path: &str) -> u64 {
        self.open(path).map_or(0, Unit::memory)
    }

    fn starved(&mut self, path: &str) -> f64 {
        self.open(path).map_or(0.0, Unit::starved)
    }

    fn reclaim(&mut self, path: &str, bytes: u64) {
        if let Ok(unit) = Unit::open(path) {
            std::thread::spawn(move || unit.reclaim(bytes));
        }
    }

    fn clock(&mut self) -> u64 {
        std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |time| time.as_secs())
    }

    fn reading(&mut self) -> Reading {
        Reading::take()
    }

    fn loads(&mut self) -> HashMap<u32, (u64, u64)> {
        parse_loads(&std::fs::read_to_string("/proc/stat").unwrap_or_default())
    }

    fn short(&mut self) -> bool {
        let info = std::fs::read_to_string("/proc/meminfo").unwrap_or_default();
        let pressure = std::fs::read_to_string("/proc/pressure/memory").unwrap_or_default();
        is_short(&info, &pressure)
    }

    fn all_memory(&mut self) -> u64 {
        let info = std::fs::read_to_string("/proc/meminfo").unwrap_or_default();
        let kilobytes = info.lines().find_map(|line| line.strip_prefix("MemTotal:")?.split_whitespace().next());
        kilobytes.and_then(|number| number.parse::<u64>().ok()).unwrap_or(0) << 10
    }

    fn check(
        &mut self,
        app: &App,
        settings: &Settings,
        media: &Media,
        copied: Option<&str>,
        thorough: bool,
        now: f64,
    ) -> Vec<Busy> {
        self.senses.media.clone_from(media);
        self.senses.copied = copied.map(str::to_owned);
        self.senses.check(app, settings, &Processes::read(), thorough, now)
    }

    fn patience(&mut self) -> Option<f64> {
        hypr::patience()
    }

    fn go_to(&mut self, address: &str) -> Result<()> {
        hypr::go_to(address)
    }

    fn stop(&mut self, unit: &str) -> Result<()> {
        Bus::user()?.stop(unit)
    }

    fn tell(&mut self, title: &str, text: &str, button: &str, command: &[&str]) {
        let mut send = Command::new("reynard-notification-send");
        send.args(["--app-name", "Backstage", "-g", "\u{f205b}", "--body-text", text, title]);
        if !button.is_empty() {
            send.args(["--action", button]).args(command);
        }
        if let Ok(mut child) = send.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn() {
            std::thread::spawn(move || child.wait());
        }
    }
}

fn parse_loads(stat: &str) -> HashMap<u32, (u64, u64)> {
    let line = |line: &str| {
        let mut fields = line.strip_prefix("cpu")?.split_whitespace();
        let cpu = fields.next()?.parse().ok()?;
        let times: Vec<u64> = fields.take(8).map_while(|field| field.parse().ok()).collect();
        let (all, idle) = (times.iter().sum::<u64>(), times.get(3)? + times.get(4)?);
        (!line.starts_with("cpu ")).then_some((cpu, (all - idle, all)))
    };
    stat.lines().filter_map(line).collect()
}

fn is_short(info: &str, pressure: &str) -> bool {
    let get = |name: &str| {
        let line = info.lines().find_map(|line| line.strip_prefix(name)?.strip_prefix(':'));
        line.and_then(|line| line.split_whitespace().next()?.parse::<f64>().ok())
    };
    let low = get("MemTotal").zip(get("MemAvailable")).is_some_and(|(all, free)| all > 0.0 && free / all < 0.15);
    let some = pressure
        .lines()
        .find(|line| line.starts_with("some "))
        .and_then(|line| line.split("avg10=").nth(1)?.split(' ').next()?.parse::<f64>().ok());
    low || some.is_some_and(|waited| waited > 10.0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dice::seeds;

    #[test]
    fn how_busy_each_thread_is() {
        let loads = parse_loads("cpu  9 9 9 9 9 9 9 9 0 0\ncpu3 10 0 5 80 5 0 0 0 0 0\ncpu4 1\nintr 5\n");
        assert_eq!(loads, HashMap::from([(3, (15, 100))]));
    }

    #[test]
    fn when_memory_is_short() {
        let info = |free: u32| format!("MemTotal:       16000000 kB\nMemFree: 1 kB\nMemAvailable:   {free} kB\n");
        let calm = "some avg10=0.00 avg60=0.00 avg300=0.00 total=1\nfull avg10=99.00 avg60=0 avg300=0 total=1\n";
        assert!(!is_short(&info(8000000), calm));
        assert!(is_short(&info(1000000), calm));
        assert!(is_short(&info(8000000), "some avg10=22.50 avg60=0.00 avg300=0.00 total=1\n"));
        assert!(!is_short("", "") && !is_short("MemTotal: x\nMemAvailable:\n", "some avg10=\n"));
    }

    #[test]
    fn whatever_the_kernel_says() {
        let stat = "cpu  1 2 3 4 5 6 7 8 0 0\ncpu0 10 0 5 100 5 0 0 0 0 0\ncpu31 1 1 1 1 1 1 1 1 1 1\nintr 5\n";
        let info = "MemTotal: 32000000 kB\nMemAvailable: 100 kB\n";
        for mut dice in seeds(4000) {
            parse_loads(&dice.mangled(stat));
            is_short(&dice.mangled(info), &dice.mangled("some avg10=99.00 avg60=1.00 avg300=0.00 total=1\n"));
            crate::cores::parse_list(&dice.mangled("0-3,8,10-12"));
            crate::settings::bytes(&dice.mangled("1536MiB"));
        }
    }
}
