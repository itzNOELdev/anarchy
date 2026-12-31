//! What Hyprland shows: every window, and whether it can be seen.

use anyhow::{Context, Result, bail};
use serde_json::Value;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Window {
    pub address: String,
    pub class: String,
    pub title: String,
    pub pid: u32,
    pub workspace: String,
    /// It is on screen, whether or not something lies over it.
    pub shown: bool,
    /// It keeps the screen from going dark, as a video does.
    pub inhibits: bool,
}

/// One look at the desktop.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Look {
    pub windows: Vec<Window>,
    /// The address of the window in use.
    pub active: String,
    pub fullscreen: bool,
    /// Locked, or every screen is off.
    pub covered: bool,
    /// Hyprland asks whether to close an app that doesn't answer.
    pub doubted: bool,
}

fn socket(name: &str) -> Result<PathBuf> {
    let runtime = std::env::var_os("XDG_RUNTIME_DIR").context("XDG_RUNTIME_DIR is not set")?;
    let session = std::env::var_os("HYPRLAND_INSTANCE_SIGNATURE").context("Hyprland is not running")?;
    Ok(PathBuf::from(runtime).join("hypr").join(session).join(name))
}

fn ask(what: &str) -> Result<Value> {
    let mut stream = UnixStream::connect(socket(".socket.sock")?)?;
    stream.set_read_timeout(Some(Duration::from_secs(3)))?;
    stream.write_all(format!("j/{what}").as_bytes())?;
    let mut text = Vec::new();
    stream.take(8 << 20).read_to_end(&mut text)?;
    serde_json::from_slice(&text).with_context(|| format!("Hyprland's answer to {what} can't be read"))
}

/// Shows a window, wherever it is.
pub fn go_to(address: &str) -> Result<()> {
    if address.is_empty() || !address.bytes().all(|c| c.is_ascii_alphanumeric()) {
        bail!("{address:?} is not a window");
    }
    let mut stream = UnixStream::connect(socket(".socket.sock")?)?;
    write!(stream, "eval hl.dispatch(hl.dsp.focus({{ window = \"address:{address}\" }}))")?;
    let mut said = String::new();
    stream.read_to_string(&mut said)?;
    if said.trim() != "ok" {
        bail!("Hyprland: {}", said.trim());
    }
    Ok(())
}

/// How many seconds an app may be silent before Hyprland asks whether to close it, or none
/// where it never does.
pub fn patience() -> Option<f64> {
    let get = |name: &str| ask(&format!("getoption {name}")).ok();
    let asks = get("misc:enable_anr_dialog")
        .is_none_or(|v| v["bool"].as_bool() != Some(false) && v["int"].as_i64() != Some(0));
    let missed = get("misc:anr_missed_pings").and_then(|v| v["int"].as_f64()).unwrap_or(3.0);
    asks.then_some(missed * 1.5)
}

fn text(value: &Value) -> String {
    value.as_str().unwrap_or_default().to_owned()
}

impl Look {
    pub fn take() -> Result<Self> {
        let (monitors, clients) = (ask("monitors")?, ask("clients")?);
        let locked = ask("locked").is_ok_and(|v| v["locked"].as_bool() == Some(true));
        let active = ask("activewindow").unwrap_or_default();
        Self::read(&monitors, &clients, &active, locked).context("Hyprland's answer is not what it should be")
    }

    pub fn read(monitors: &Value, clients: &Value, active: &Value, locked: bool) -> Option<Self> {
        let monitors = monitors.as_array()?;
        let mut on_show = Vec::new();
        for monitor in monitors.iter().filter(|monitor| monitor["disabled"].as_bool() != Some(true)) {
            on_show.push(text(&monitor["activeWorkspace"]["name"]));
            on_show.push(text(&monitor["specialWorkspace"]["name"]));
        }
        let mut windows = Vec::new();
        for client in clients.as_array()? {
            if client["mapped"].as_bool() == Some(false) {
                continue;
            }
            let workspace = text(&client["workspace"]["name"]);
            let is = |what: &str| client[what].as_bool() == Some(true);
            let class = text(&client["class"]);
            windows.push(Window {
                address: text(&client["address"]),
                class: if class.is_empty() { text(&client["initialClass"]) } else { class },
                title: text(&client["title"]),
                pid: client["pid"].as_u64().and_then(|pid| pid.try_into().ok()).unwrap_or(0),
                // The other tabs of a group are hidden.
                shown: !is("hidden") && (is("pinned") || !workspace.is_empty() && on_show.contains(&workspace)),
                inhibits: is("inhibitingIdle"),
                workspace,
            });
        }
        let dark =
            !monitors.is_empty() && monitors.iter().all(|monitor| monitor["dpmsStatus"].as_bool() == Some(false));
        // The screensaver is a window over everything.
        let saver = windows.iter().any(|window| window.shown && window.class == "org.reynard.screensaver");
        let doubted = windows.iter().any(|w| w.class.contains("hyprland-dialog") && w.title.contains("Not Responding"));
        Some(Self {
            doubted,
            windows,
            active: text(&active["address"]),
            fullscreen: active["fullscreen"].as_u64().is_some_and(|mode| mode >= 2),
            covered: locked || dark || saver,
        })
    }
}

/// Calls `heard` with the name and the rest of every event. Ends when Hyprland does.
pub fn listen(mut heard: impl FnMut(&str, &str)) -> Result<()> {
    let mut lines = BufReader::new(UnixStream::connect(socket(".socket2.sock")?)?);
    let mut line = Vec::new();
    loop {
        line.clear();
        if lines.by_ref().take(64 << 10).read_until(b'\n', &mut line)? == 0 {
            return Ok(());
        }
        let line = String::from_utf8_lossy(&line);
        if let Some((name, rest)) = line.trim_end().split_once(">>") {
            heard(name, rest);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn what_can_be_seen() {
        let monitors = json!([
            { "activeWorkspace": { "name": "1" }, "specialWorkspace": { "name": "" }, "dpmsStatus": true, "disabled": false },
            { "activeWorkspace": { "name": "12" }, "specialWorkspace": { "name": "special:magic" }, "dpmsStatus": false },
            { "activeWorkspace": { "name": "7" }, "specialWorkspace": { "name": "" }, "dpmsStatus": false, "disabled": true },
        ]);
        let window = |name: &str, workspace: &str, more: Value| {
            let mut window = json!({ "address": name, "class": name, "pid": 1, "mapped": true, "hidden": false, "pinned": false,
                "workspace": { "name": workspace } });
            window.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
            window
        };
        let clients = json!([
            window("first", "1", json!({})),
            window("second", "12", json!({})),
            window("scratch", "special:magic", json!({})),
            window("elsewhere", "2", json!({})),
            window("pinned", "2", json!({ "pinned": true })),
            window("tab", "1", json!({ "hidden": true })),
            window("off", "7", json!({})),
            window("gone", "1", json!({ "mapped": false })),
        ]);
        let look = Look::read(&monitors, &clients, &json!({ "address": "first", "fullscreen": 2 }), false).unwrap();
        let shown: Vec<_> = look.windows.iter().filter(|w| w.shown).map(|w| w.class.as_str()).collect();
        assert_eq!(shown, ["first", "second", "scratch", "pinned"]);
        assert_eq!(look.windows.len(), 7);
        assert!(look.fullscreen && !look.covered);
        assert!(Look::read(&json!("no"), &clients, &json!({}), false).is_none());
    }
}
