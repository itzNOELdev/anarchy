//! What apps are doing: sound, calls, downloads, commands. Each look costs a little, so it
//! is only taken when an app is about to be slowed or paused, or something was heard.

use crate::apps::App;
use crate::bus::Bus;
use crate::level::{Busy, MEASURE, MEASURING};
use crate::procs::{self, Processes};
use crate::settings::Settings;
use crate::unit::{self, Unit};
use serde_json::Value;
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::process::{Command, Stdio};

/// One line of `ss`: a connection, and the unit that has it.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Connection {
    listens: bool,
    local: String,
    peer: String,
    unit: String,
    id: String,
    received: u64,
}

fn output(program: &str, args: &[&str]) -> Option<String> {
    let out = Command::new(program).args(args).stdin(Stdio::null()).stderr(Stdio::null()).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

pub fn parse_connections(text: &str) -> Vec<Connection> {
    let mut out = Vec::new();
    for line in text.lines() {
        let words: Vec<&str> = line.split_whitespace().collect();
        let [state, _, _, local, peer, rest @ ..] = words.as_slice() else { continue };
        let get = |name: &str| rest.iter().find_map(|word| word.strip_prefix(name)).unwrap_or_default();
        out.push(Connection {
            listens: *state == "LISTEN",
            local: (*local).to_owned(),
            peer: (*peer).to_owned(),
            unit: get("cgroup:/").to_owned(),
            id: get("ino:").to_owned(),
            received: get("bytes_received:").parse().unwrap_or(0),
        });
    }
    out
}

pub fn connections() -> Vec<Connection> {
    parse_connections(&output("ss", &["-taineOH"]).unwrap_or_default())
}

fn here(address: &str) -> bool {
    address.starts_with("127.") || address.starts_with("[::1]") || address.starts_with("[::ffff:127.")
}

/// Whether another app is connected to a server of this one.
fn serves(units: &BTreeSet<String>, all: &[Connection]) -> bool {
    let port = |address: &str| address.rsplit(':').next().unwrap_or_default().to_owned();
    let ports: BTreeSet<String> =
        all.iter().filter(|c| c.listens && units.contains(&c.unit)).map(|c| port(&c.local)).collect();
    all.iter().any(|c| {
        !c.listens && here(&c.peer) && ports.contains(&port(&c.peer)) && !units.contains(&c.unit) && !c.unit.is_empty()
    })
}

/// Who plays, records or watches: process and what it does, from PipeWire.
pub fn parse_media(dump: &Value) -> Vec<(u32, &'static str)> {
    let all: &[Value] = dump.as_array().map_or(&[], Vec::as_slice);
    let mut clients: HashMap<u64, [u32; 2]> = HashMap::new();
    let number = |value: &Value| value.as_u64().or_else(|| value.as_str()?.parse().ok());
    for object in all.iter().filter(|object| object["type"] == "PipeWire:Interface:Client") {
        let props = &object["info"]["props"];
        let pid = |name: &str| number(&props[name]).and_then(|pid| pid.try_into().ok()).unwrap_or(0);
        clients.insert(object["id"].as_u64().unwrap_or(0), [pid("pipewire.sec.pid"), pid("application.process.id")]);
    }
    let mut out = Vec::new();
    for object in all.iter().filter(|object| object["type"] == "PipeWire:Interface:Node") {
        let info = &object["info"];
        if info["state"] != "running" {
            continue;
        }
        let what = match info["props"]["media.class"].as_str() {
            Some("Stream/Output/Audio") => "sound",
            Some("Stream/Input/Audio") => "microphone",
            Some("Stream/Input/Video") if info["props"]["media.role"] == "Camera" => "camera",
            Some("Stream/Input/Video") => "sharing",
            _ => continue,
        };
        let client = number(&info["props"]["client.id"]).and_then(|id| clients.get(&id));
        out.extend(client.into_iter().flatten().filter(|pid| **pid != 0).map(|&pid| (pid, what)));
    }
    out
}

#[derive(Default)]
pub struct Senses {
    /// What each unit plays or records, as of the last time something was heard.
    pub media: BTreeMap<String, BTreeSet<&'static str>>,
    /// The app that was in use as something was copied.
    pub copied: Option<String>,
    samples: HashMap<String, Sample>,
}

struct Sample {
    at: f64,
    received: BTreeMap<String, u64>,
    written: u64,
    used: u64,
}

/// Bytes a second that count as a download, and percent of a core that counts as work.
const DOWNLOAD: f64 = 150_000.0;
const WORK: f64 = 2.0;

fn busy(why: impl Into<String>, full: bool) -> Busy {
    Busy { why: why.into(), full }
}

impl Senses {
    /// Everything that keeps an app going. `thorough` is for before it is paused, and may
    /// answer `MEASURING`: then it has to be asked again a few seconds later.
    pub fn check(
        &mut self,
        app: &App,
        settings: &Settings,
        processes: &Processes,
        thorough: bool,
        now: f64,
    ) -> Vec<Busy> {
        let mut out = Vec::new();
        if app.shared {
            out.push(busy("shared", true));
        }
        for what in ["sound", "microphone", "camera", "sharing"] {
            if settings.is(what)
                && app.units.iter().any(|unit| self.media.get(unit).is_some_and(|does| does.contains(what)))
            {
                out.push(busy(what, true));
            }
        }
        let inside: Vec<_> = processes.inside(&app.units).collect();
        if settings.is("serving")
            && let Some((_, tunnel)) = inside.iter().find(|(_, process)| settings.lists("tunnels", &process.name))
        {
            out.push(busy(format!("serving:{}", tunnel.name), true));
        }
        let terminal = app.windows.iter().any(|window| settings.lists("terminals", &window.class));
        if settings.is("commands") && terminal {
            out.extend(working(processes, &app.units, settings).map(|why| busy(why, true)));
        }
        if !out.is_empty() {
            return out;
        }

        let connections = connections();
        if settings.is("serving") && serves(&app.units, &connections) {
            out.push(busy("serving", false));
        }
        if settings.is("commands") && terminal && connections.iter().any(|c| c.listens && app.units.contains(&c.unit)) {
            out.push(busy("server", true));
        }
        if !thorough {
            return out;
        }
        if settings.is("camera") && inside.iter().any(|(pid, _)| procs::has_open(*pid, &["/dev/video"])) {
            out.push(busy("camera", true));
        }
        if settings.is("copied") && self.copied.as_ref() == Some(&app.key) {
            out.push(busy("copied", false));
        }
        if settings.is("asked") && (app.windows.iter().any(|window| window.inhibits) || asked(&app.units)) {
            out.push(busy("asked", false));
        }
        if !out.is_empty() {
            return out;
        }

        // Twice, and what came in between is how fast it is.
        let units: Vec<Unit> = app.units.iter().filter_map(|path| Unit::open(path).ok()).collect();
        let sample = Sample {
            at: now,
            received: connections
                .iter()
                .filter(|c| app.units.contains(&c.unit))
                .map(|c| (c.id.clone(), c.received))
                .collect(),
            written: units.iter().map(Unit::written).sum(),
            used: units.iter().map(Unit::used).sum(),
        };
        let Some(before) = self.samples.get(&app.key).filter(|before| now - before.at <= 90.0) else {
            self.samples.insert(app.key.clone(), sample);
            return vec![busy(MEASURING, false)];
        };
        let time = now - before.at;
        if time < MEASURE * 0.6 {
            return vec![busy(MEASURING, false)];
        }
        let received: u64 = sample
            .received
            .iter()
            .map(|(id, now)| now.saturating_sub(before.received.get(id).copied().unwrap_or(0)))
            .sum();
        let written = sample.written.saturating_sub(before.written);
        if settings.is("downloads") && received.max(written) as f64 / time > DOWNLOAD {
            out.push(busy("downloads", false));
        }
        if settings.is("commands")
            && terminal
            && sample.used.saturating_sub(before.used) as f64 / time / 10_000.0 > WORK
        {
            out.push(busy("working", true));
        }
        self.samples.remove(&app.key);
        out
    }
}

/// The apps that asked the computer to stay awake.
fn asked(units: &BTreeSet<String>) -> bool {
    let list =
        ["org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "ListInhibitors"];
    let Ok(answer) = Bus::system().and_then(|bus| bus.call(list, |_| Ok(()))) else { return false };
    let mut found = false;
    if answer.enter(b'a', c"(ssssuu)") {
        while answer.enter(b'r', c"ssssuu") {
            let what = answer.read_text().unwrap_or_default();
            answer.skip(c"ss");
            let mode = answer.read_text().unwrap_or_default();
            answer.skip(c"u");
            let pid = answer.read_small().unwrap_or(0);
            answer.leave();
            let holds = mode.starts_with("block")
                && ["sleep", "idle", "shutdown"].iter().any(|w| what.split(':').any(|x| x == *w));
            found |= holds && unit::of_process(pid).is_some_and(|unit| units.contains(&unit));
        }
    }
    found
}

/// What a terminal, or an editor, has running in it, if that is more than waiting for keys.
fn working(processes: &Processes, units: &BTreeSet<String>, settings: &Settings) -> Option<String> {
    let mut command = None;
    for (pid, process) in processes.inside(units) {
        let name = process.name.as_str();
        // Agents written for node and python are called that, and are what they were given.
        let given = || {
            procs::command(pid).get(1).and_then(|word| word.rsplit('/').next().map(str::to_owned)).unwrap_or_default()
        };
        if settings.lists("agents", name)
            || matches!(name, "node" | "python3" | "python" | "bun" | "MainThread")
                && settings.lists("agents", &given())
        {
            return Some(format!("agent:{name}"));
        }
        let follows = || name == "less" && procs::command(pid).iter().any(|word| word == "+F");
        let in_front = process.terminal != 0 && process.group as i32 == process.in_front && process.group == pid;
        if in_front && (!settings.lists("resting", name) || follows()) {
            command = Some(format!("command:{name}"));
        } else if ["tmux", "zellij", "screen", "SCREEN"].iter().any(|shared| name.starts_with(shared))
            || process.terminal != 0 && settings.lists("workers", name)
        {
            command.get_or_insert(format!("command:{name}"));
        }
    }
    command
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dice::seeds;
    use crate::procs::Process;
    use crate::settings::tests::settings;
    use serde_json::json;

    const SS: &str = "\
LISTEN 0 4096 127.0.0.1:5173 0.0.0.0:* uid:1000 ino:11 sk:1 cgroup:/app/code.scope <->
ESTAB 0 0 127.0.0.1:44000 127.0.0.1:5173 uid:1000 ino:12 sk:2 cgroup:/app/helium.scope <-> ts bytes_sent:7 bytes_received:9 segs_out:1
ESTAB 0 0 127.0.0.1:5173 127.0.0.1:44000 uid:1000 ino:13 sk:3 cgroup:/app/code.scope <-> bytes_received:5
ESTAB 0 0 192.168.1.2:4000 1.2.3.4:443 timer:(keepalive,20sec,0) uid:1000 ino:14 sk:4 cgroup:/app/helium.scope <-> bytes_received:1000
broken";

    #[test]
    fn whose_connection_is_whose() {
        let all = parse_connections(SS);
        assert_eq!(all.len(), 4);
        assert_eq!((all[3].received, all[3].unit.as_str(), all[3].id.as_str()), (1000, "app/helium.scope", "14"));
        assert!(serves(&BTreeSet::from(["app/code.scope".into()]), &all));
        assert!(!serves(&BTreeSet::from(["app/helium.scope".into()]), &all));
    }

    #[test]
    fn who_plays_and_who_only_could() {
        let dump = json!([
            { "id": 5, "type": "PipeWire:Interface:Client", "info": { "props": { "pipewire.sec.pid": 50, "application.process.id": "2" } } },
            { "id": 6, "type": "PipeWire:Interface:Client", "info": { "props": { "pipewire.sec.pid": 60 } } },
            { "id": 7, "type": "PipeWire:Interface:Node", "info": { "state": "running", "props": { "media.class": "Stream/Output/Audio", "client.id": 5 } } },
            { "id": 8, "type": "PipeWire:Interface:Node", "info": { "state": "idle", "props": { "media.class": "Stream/Output/Audio", "client.id": 6 } } },
            { "id": 9, "type": "PipeWire:Interface:Node", "info": { "state": "running", "props": { "media.class": "Stream/Input/Video", "client.id": 6 } } },
            { "id": 10, "type": "PipeWire:Interface:Node", "info": { "state": "running", "props": { "media.class": "Audio/Sink", "client.id": 6 } } },
        ]);
        assert_eq!(parse_media(&dump), [(50, "sound"), (2, "sound"), (60, "sharing")]);
        assert!(parse_media(&Value::Null).is_empty());
    }

    #[test]
    fn a_terminal_that_only_waits() {
        let units = BTreeSet::from(["tab".to_owned()]);
        let process = |group: u32, in_front: i32, name: &str| Process {
            parent: 1,
            group,
            terminal: 34816,
            in_front,
            name: name.into(),
            unit: "tab".into(),
        };
        let mine = settings(json!({}));
        let does = |all: Vec<(u32, Process)>| working(&Processes(HashMap::from_iter(all)), &units, &mine);
        assert_eq!(does(vec![(10, process(10, 10, "fish"))]), None);
        assert_eq!(does(vec![(10, process(10, 11, "fish")), (11, process(11, 11, "btop"))]), None);
        assert_eq!(
            does(vec![(10, process(10, 11, "fish")), (11, process(11, 11, "ffmpeg"))]).unwrap(),
            "command:ffmpeg"
        );
        // Sent to the background, it still builds.
        assert_eq!(does(vec![(10, process(10, 10, "fish")), (11, process(11, 10, "cargo"))]).unwrap(), "command:cargo");
        assert_eq!(does(vec![(10, process(10, 11, "fish")), (11, process(11, 11, "claude"))]).unwrap(), "agent:claude");
        // A language server has no terminal, and is no work.
        let server = Process { terminal: 0, ..process(12, -1, "node") };
        assert_eq!(does(vec![(10, process(10, 10, "fish")), (12, server)]), None);
    }

    #[test]
    fn a_shared_terminal_server_and_an_agent_anywhere() {
        let units = BTreeSet::from(["tab".to_owned()]);
        let mine = settings(json!({}));
        let does = |terminal: i32, in_front: i32, name: &str| {
            let process = Process { parent: 1, group: 10, terminal, in_front, name: name.into(), unit: "tab".into() };
            working(&Processes(HashMap::from([(10, process)])), &units, &mine)
        };
        // What runs in one of these can't be seen from here, so it may be anything.
        for name in ["tmux: server", "tmux: client", "zellij", "screen", "SCREEN"] {
            assert_eq!(does(0, -1, name).unwrap(), format!("command:{name}"));
        }
        for name in ["claude", "codex", "opencode"] {
            assert_eq!(does(0, -1, name).unwrap(), format!("agent:{name}"), "with no terminal at all");
        }
        for name in ["fish", "zsh", "lazygit", "nvim", "btop"] {
            assert_eq!(does(34816, 10, name), None, "{name} waits for keys");
        }
        for name in ["ffmpeg", "a.out", "cargo", "ssh"] {
            assert_eq!(does(34816, 10, name).unwrap(), format!("command:{name}"));
        }
    }

    #[test]
    fn any_answer_about_connections() {
        for mut dice in seeds(4000) {
            let all = parse_connections(&dice.mangled(SS));
            assert!(all.len() <= 40);
            serves(&BTreeSet::from(["app/code.scope".into(), String::new()]), &all);
        }
    }

    #[test]
    fn any_answer_about_sound() {
        let dump = r#"[{"id":5,"type":"PipeWire:Interface:Client","info":{"props":{"pipewire.sec.pid":50}}},
            {"id":7,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Stream/Output/Audio","client.id":5}}}]"#;
        let mut heard = 0;
        for mut dice in seeds(4000) {
            let said = parse_media(&serde_json::from_str(&dice.mangled(dump)).unwrap_or_default());
            assert!(said.iter().all(|(pid, _)| *pid != 0));
            heard += said.len();
            parse_media(&dice.json(0));
        }
        assert!(heard > 0, "none of it was right enough to count");
    }

    #[test]
    fn any_table_of_processes() {
        const NAMES: [&str; 9] = ["fish", "tmux: server", "node", "claude", "cargo", "less", "", "\u{1b}[2J", "a) (b"];
        let mine = settings(json!({}));
        for mut dice in seeds(3000) {
            let mut all = HashMap::new();
            for _ in 0..dice.roll(30) {
                // Far from any real process, whose command would be read.
                let mut pid = || 5_000_000 + dice.roll(20) as u32;
                let (own, parent, group, in_front) = (pid(), pid(), pid(), pid() as i32);
                let process = Process {
                    parent: if dice.roll(6) == 0 { own } else { parent },
                    group: if dice.roll(2) == 0 { own } else { group },
                    terminal: *dice.one(&[0, 34816, -1]),
                    in_front: if dice.roll(2) == 0 { own as i32 } else { in_front },
                    name: (*dice.one(&NAMES)).into(),
                    unit: (*dice.one(&["tab", "other", ""])).into(),
                };
                all.insert(own, process);
            }
            let processes = Processes(all);
            let agent = processes.0.values().any(|process| process.unit == "tab" && process.name == "claude");
            let does = working(&processes, &BTreeSet::from(["tab".to_owned()]), &mine);
            assert_eq!(agent, does.is_some_and(|does| does.starts_with("agent:")));
            processes.0.keys().for_each(|&pid| assert!(processes.tree(pid).contains(&pid)));
        }
    }
}
