//! One use of the mouse or keyboard. The question and the input are about
//! the same window, even if the user takes a while to answer.

use crate::hub::{Ask, Hub};
use crate::rules::Level;
use crate::screen::Rect;
use crate::{minds, screen, tools};
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::io::{Read, Write};
use std::os::fd::AsFd;
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::{Duration, Instant};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::wl_output::{self, WlOutput};
use wayland_client::protocol::wl_pointer::{Axis, AxisSource, ButtonState};
use wayland_client::protocol::wl_registry::{self, WlRegistry};
use wayland_client::protocol::wl_seat::WlSeat;
use wayland_client::{Connection, Dispatch, QueueHandle, delegate_noop};
use wayland_protocols_misc::zwp_virtual_keyboard_v1::client::{
    zwp_virtual_keyboard_manager_v1::ZwpVirtualKeyboardManagerV1, zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1,
};
use wayland_protocols_wlr::virtual_pointer::v1::client::zwlr_virtual_pointer_manager_v1::ZwlrVirtualPointerManagerV1;
use wayland_protocols_wlr::virtual_pointer::v1::client::zwlr_virtual_pointer_v1::ZwlrVirtualPointerV1;

type Point = (i64, i64);

static USING: Mutex<()> = Mutex::new(());
const LEFT: u32 = 0x110;
const RETURN: u32 = 28;
const KP_ENTER: u32 = 96;
const SHIFT: u32 = 1;
const CTRL: u32 = 4;
const ALT: u32 = 8;

enum Action<'a> {
    Move(Point),
    Click(Point, &'a str, bool, bool),
    Drag(Point, Point),
    Scroll(Point, i32),
    Type(&'a str),
    Press(&'a str, u32, u32),
}

impl<'a> Action<'a> {
    fn read(args: &'a Value) -> Result<Self> {
        let number = |key: &str| {
            args[key]
                .as_i64()
                .filter(|&n| i32::try_from(n).is_ok())
                .with_context(|| format!("Give an integer for {key}"))
        };
        let start = || -> Result<Point> { Ok((number("x")?, number("y")?)) };
        let kind = args["action"].as_str().context("Give one action.")?;
        for field in args.as_object().unwrap().keys() {
            let fits = match field.as_str() {
                "action" | "why" => true,
                "x" | "y" => matches!(kind, "move" | "click" | "drag" | "scroll"),
                "to_x" | "to_y" => kind == "drag",
                "button" | "count" | "sends" => kind == "click",
                "steps" => kind == "scroll",
                "text" => kind == "type",
                "key" => kind == "press",
                _ => false,
            };
            if !fits {
                bail!("Give only the fields for one action.");
            }
        }
        let action = match kind {
            "move" => Self::Move(start()?),
            "click" => {
                let button = args
                    .get("button")
                    .map_or(Some("left"), Value::as_str)
                    .filter(|b| matches!(*b, "left" | "right" | "middle"))
                    .context("Choose the left, right or middle button.")?;
                let twice = match args.get("count").map(Value::as_u64) {
                    None | Some(Some(1)) => false,
                    Some(Some(2)) => true,
                    _ => bail!("Click once or twice."),
                };
                let sends = args.get("sends").map_or(Some(false), Value::as_bool).context("Is sends true or false?")?;
                Self::Click(start()?, button, twice, sends)
            }
            "drag" => Self::Drag(start()?, (number("to_x")?, number("to_y")?)),
            "scroll" => {
                let steps = number("steps")? as i32;
                if steps == 0 || steps.unsigned_abs() > 100 {
                    bail!("Scroll between 1 and 100 steps up or down.");
                }
                Self::Scroll(start()?, steps)
            }
            "type" => {
                let text = args["text"].as_str().filter(|s| !s.is_empty()).context("Give the text to type.")?;
                if text.chars().count() > 1000
                    || text.chars().any(|c| c.is_control() && !matches!(c, '\n' | '\r' | '\t'))
                {
                    bail!("Give up to 1000 characters, without control characters other than tabs and newlines.");
                }
                Self::Type(text)
            }
            "press" => {
                let name = args["key"]
                    .as_str()
                    .filter(|s| s.len() <= 60 && !s.chars().any(char::is_control))
                    .context("Give one key combination.")?;
                let (code, mods) = combination(name)?;
                Self::Press(name, code, mods)
            }
            _ => bail!("Choose one action: move, click, drag, scroll, type or press."),
        };
        Ok(action)
    }

    fn level(&self) -> Level {
        let sends = match self {
            Self::Click(_, _, _, sends) => *sends,
            Self::Type(text) => text.contains(['\r', '\n']),
            Self::Press(_, RETURN | KP_ENTER, _) => true,
            _ => false,
        };
        if sends { Level::Each("This may send something or make a change you can't take back.") } else { Level::Major }
    }

    fn describe(&self) -> String {
        match self {
            Self::Move((x, y)) => format!("Move the pointer to {x}, {y}"),
            Self::Click((x, y), button, twice, _) => {
                let click = if *twice { "Double-click" } else { "Click" };
                let with = if *button == "left" { String::new() } else { format!(" with the {button} button") };
                format!("{click}{with} at {x}, {y}")
            }
            Self::Drag((x, y), (a, b)) => format!("Drag from {x}, {y} to {a}, {b}"),
            Self::Scroll((x, y), steps) => {
                let way = if *steps < 0 { "up" } else { "down" };
                format!("Scroll {way} {} steps at {x}, {y}", steps.abs())
            }
            Self::Type(text) => format!("Type {text:?}"),
            Self::Press(name, ..) => format!("Press {name}"),
        }
    }

    // A drag stays in one window. Check the whole rectangle before pressing,
    // including anything that might cover the middle of it.
    fn area(&self) -> Option<Rect> {
        let ((x, y), (a, b)) = match *self {
            Self::Move(p) | Self::Click(p, ..) | Self::Scroll(p, _) => (p, p),
            Self::Drag(p, q) => (p, q),
            _ => return None,
        };
        Some(Rect { x: x.min(a), y: y.min(b), w: (x - a).abs() + 1, h: (y - b).abs() + 1 })
    }
}

// Only these evdev codes ever reach the keyboard. No raw codes, modifier
// keys, Super aliases or XF86Switch_VT keysyms from the agent.
fn combination(name: &str) -> Result<(u32, u32)> {
    let lower = name.to_ascii_lowercase();
    let mut parts = lower.split('+').map(str::trim);
    let key = parts.next_back().unwrap_or_default();
    let mut mods = 0;
    for part in parts {
        mods |= match part {
            "shift" => SHIFT,
            "control" | "ctrl" => CTRL,
            "alt" => ALT,
            _ => bail!("Only Ctrl, Alt and Shift can go with a key."),
        };
    }
    if mods & CTRL != 0 && mods & ALT != 0 {
        bail!("I can't press Ctrl and Alt together.");
    }
    let code = match key {
        "return" | "enter" => RETURN,
        "kp_enter" => KP_ENTER,
        "tab" => 15,
        "space" => 57,
        "escape" | "esc" => 1,
        "backspace" => 14,
        "delete" => 111,
        "home" => 102,
        "end" => 107,
        "pageup" | "page_up" => 104,
        "pagedown" | "page_down" => 109,
        "up" => 103,
        "down" => 108,
        "left" => 105,
        "right" => 106,
        "f11" => 87,
        "f12" => 88,
        _ => {
            let rows = [(2, "1234567890-="), (16, "qwertyuiop[]"), (30, "asdfghjkl;'`"), (43, "\\zxcvbnm,./")];
            if key.len() == 1
                && let Some(code) = rows.iter().find_map(|(n, row)| row.find(key).map(|i| n + i as u32))
            {
                code
            } else if let Some(n @ 1..=10) = key.strip_prefix('f').and_then(|s| s.parse::<u32>().ok()) {
                58 + n
            } else {
                bail!("I can't press that key.");
            }
        }
    };
    Ok((code, mods))
}

fn terminal(name: &str) -> bool {
    name.starts_with("org.anarchy.")
        || name.starts_with("tui.")
        || matches!(name, "foot" | "footclient" | "org.codeberg.dnkl.foot" | "st" | "kgx" | "rio")
        || [
            "alacritty",
            "ghostty",
            "kitty",
            "wezterm",
            "konsole",
            "xterm",
            "rxvt",
            "tilix",
            "terminator",
            "gnome.console",
            "ptyxis",
            "gnome.kgx",
            "guake",
            "yakuake",
            "terminology",
            "terminal",
        ]
        .iter()
        .any(|word| name.contains(word))
}

/// A rule's tag ends in a star.
fn has_tag(window: &Value, name: &str) -> bool {
    let is = |tag: &Value| tag.as_str().is_some_and(|tag| tag.trim_end_matches('*') == name);
    window["tags"].as_array().is_some_and(|tags| tags.iter().any(is))
}

/// The order in which Hyprland looks for the window under the pointer.
fn height(window: &Value, special: bool) -> u8 {
    let floating = window["floating"] == true;
    let fullscreen = window["fullscreen"].as_u64().unwrap_or(0) > 0;
    let over = floating && window["allowedOverFullscreen"] != false;
    let within = if fullscreen {
        2
    } else if over {
        3
    } else {
        u8::from(floating)
    };
    if floating && window["pinned"] == true { 8 } else { within + if special { 4 } else { 0 } }
}

fn refused(window: &Value) -> bool {
    if screen::passwords(window) || has_tag(window, "terminal") {
        return true;
    }
    ["class", "initialClass", "title", "initialTitle", "namespace"].iter().any(|&field| {
        let name = window[field].as_str().unwrap_or_default().to_ascii_lowercase();
        if matches!(field, "class" | "initialClass") && terminal(&name) {
            return true;
        }
        [
            "anarchy-jill",
            "anarchy.jill",
            "polkit",
            "policykit",
            "pinentry",
            "askpass",
            "pkexec",
            "sudo",
            "authenticat",
            "authoriz",
            "authoris",
            "auth-agent",
            "pam-auth",
            "fingerprint",
            "passkey",
            "password",
            "passphrase",
            "passcode",
            "enter pin",
            "enter your pin",
            "pin required",
            "unlock",
            "keyring",
            "kwallet",
            "hyprlock",
            "login",
            "log in",
            "sign in",
            "sign-in",
            "terminal",
            "bitwarden",
            "keepass",
            "proton pass",
        ]
        .iter()
        .any(|word| name.contains(word))
    })
}

#[derive(Clone, PartialEq)]
struct Window {
    address: String,
    id: String,
    class: String,
    title: String,
    area: Rect,
}

impl Window {
    fn read(client: &Value) -> Result<Self> {
        let field = |key: &str| client[key].as_str().context("I couldn't identify the window.");
        let class = field("class")?;
        if class.is_empty() || client["visible"] != true || client["acceptsInput"] != true {
            bail!("I couldn't find a window that accepts input.");
        }
        Ok(Self {
            address: field("address")?.into(),
            id: field("stableId")?.into(),
            class: class.into(),
            title: field("title")?.into(),
            area: Rect::window(client).context("I couldn't tell where the window is.")?,
        })
    }
}

#[derive(PartialEq)]
struct Target {
    front: Option<Window>,
    window: Window,
    output: String,
    screen: Rect,
}

/// What of a panel can be clicked, on the screen's own coordinates.
fn clickable(panel: Rect, monitor: &str, namespace: &Value, areas: &Value) -> Vec<Rect> {
    let known = areas.as_array().and_then(|all| {
        all.iter().find(|a| a["monitor"] == monitor && a["namespace"] == *namespace)?["areas"].as_array()
    });
    let Some(known) = known else { return vec![panel] };
    let area = |a: &Value| -> Option<Rect> {
        Some(Rect { x: panel.x + a[0].as_i64()?, y: panel.y + a[1].as_i64()?, w: a[2].as_i64()?, h: a[3].as_i64()? })
    };
    // One that can't be read counts whole.
    known.iter().map(|a| area(a).unwrap_or(panel)).collect()
}

/// `areas` is None before the question, when no panel is in the way yet.
fn target(
    active: &Value,
    monitors: &Value,
    clients: &Value,
    layers: &Value,
    area: Option<Rect>,
    areas: Option<&Value>,
) -> Result<Target> {
    let monitors = monitors.as_array().context("I couldn't find the screens.")?;
    let mut output = None;
    for m in monitors {
        let scale = m["scale"].as_f64().filter(|s| *s > 0.0).context("I couldn't tell the screen's scale.")?;
        let screen = Rect::monitor(m, scale).context("I couldn't tell the screen's size.")?;
        let name = m["name"].as_str().context("I couldn't identify the screen.")?;
        if area.map_or(m["id"] == active["monitor"], |a| a.inside(screen) == Some(a)) {
            output = Some((name.to_owned(), screen));
        }

        // Layer positions are relative to the output.
        let levels = &layers[name]["levels"];
        for level in ["2", "3"] {
            for layer in levels[level].as_array().context("I couldn't check the panels.")? {
                if !(layer["namespace"] == "anarchy-jill" || layer["namespace"] == "anarchy-jill-border")
                    && refused(layer)
                {
                    bail!("An authentication panel may be open.");
                }
                if let (Some(area), Some(areas)) = (area, areas) {
                    let n = |k: &str| layer[k].as_i64().context("I couldn't tell where a panel is.");
                    let panel = Rect { x: screen.x + n("x")?, y: screen.y + n("y")?, w: n("w")?, h: n("h")? };
                    if clickable(panel, name, &layer["namespace"], areas).iter().any(|p| area.inside(*p).is_some()) {
                        bail!("I can't use the mouse on a panel.");
                    }
                }
            }
        }
    }
    let (output, screen) = output.context("The action needs to be on one screen.")?;
    let front = if active.as_object().is_some_and(|w| w.is_empty()) { None } else { Some(Window::read(active)?) };
    let client = if let Some(area) = area {
        // The top one of the windows there gets it. Never guess when two are
        // equally high, or when the top one has only a part of the area.
        let mut found: Option<(u8, Rect, &Value)> = None;
        for c in clients.as_array().context("I couldn't check the open windows.")? {
            let owner = monitors.iter().find(|m| m["id"] == c["monitor"]).unwrap_or(&Value::Null);
            if c["visible"] == false || !screen::visible(c, owner) || has_tag(c, "anarchy-tab-behind") {
                continue;
            }
            let rect = Rect::window(c).context("I couldn't tell where a window is.")?;
            let Some(overlap) = area.inside(rect) else { continue };
            let height = height(c, screen::on_special(c, owner));
            match &found {
                Some((top, ..)) if *top > height => {}
                Some((top, ..)) if *top == height && c["floating"] != true => {
                    bail!("I can't tell that just one window would get that.");
                }
                // Hyprland lists floating windows from the lowest to the highest.
                _ => found = Some((height, overlap, c)),
            }
        }
        let (_, overlap, client) = found.context("There is no window there.")?;
        if overlap != area {
            bail!("I can't tell that just one window would get that.");
        }
        client
    } else {
        // Unlike a look, typing must never fall back to focus history.
        front.as_ref().context("No app has the keyboard.")?;
        active
    };
    // A terminal can run with an app id of its own choosing.
    let exe = client["pid"].as_u64().and_then(|pid| std::fs::read_link(format!("/proc/{pid}/exe")).ok());
    if refused(client) || exe.as_ref().and_then(|p| p.file_name()).is_some_and(|s| terminal(&s.to_string_lossy())) {
        bail!("I can't use the mouse or keyboard in that window.");
    }
    Ok(Target { front, window: Window::read(client)?, output, screen })
}

// Use Hyprland's socket directly, as Warren does. One request per check,
// including between letters, without running a process each time.
fn instance() -> Result<PathBuf> {
    Ok(PathBuf::from(std::env::var("XDG_RUNTIME_DIR")?)
        .join("hypr")
        .join(std::env::var("HYPRLAND_INSTANCE_SIGNATURE")?))
}

fn socket(name: &str) -> Result<UnixStream> {
    let socket = UnixStream::connect(instance()?.join(name))?;
    socket.set_read_timeout(Some(Duration::from_millis(250)))?;
    Ok(socket)
}

fn request(command: &str) -> Result<String> {
    let mut socket = socket(".socket.sock")?;
    socket.write_all(command.as_bytes())?;
    let mut reply = String::new();
    socket.read_to_string(&mut reply)?;
    Ok(reply)
}

// Count presses, without reading which keys they were. The virtual keyboard
// goes through the same event, once per key down. The timer removes the
// listener even if the helper dies in the middle of an action.
const WATCH: &str = r#"/eval local watch = { presses = 0 }
if anarchy_jill_input then anarchy_jill_input.finish() end
function watch.finish()
  watch.listener:remove()
  if anarchy_jill_input == watch then anarchy_jill_input = nil end
end
hl.timer(watch.finish, { type = "oneshot", timeout = 30000 })
watch.listener = hl.on("input.keyboard.key", function(_, _, state)
  if state == 1 then watch.presses = watch.presses + 1 end
end)
anarchy_jill_input = watch
if not anarchy_jill_escape then
  anarchy_jill_escape = hl.bind("escape", function()
    -- During an action any key stops it, and this may be her own.
    if not anarchy_jill_input then
      hl.exec_cmd([[anarchy-shell -q shell summon anarchy.jill '{"stop":true}']])
    end
  end, { non_consuming = true, ignore_mods = true })
end
"#;

/// Escape is the user's alone again, once a task that used these ends.
pub fn let_go() {
    let _ = request("/eval if anarchy_jill_escape then anarchy_jill_escape:remove() anarchy_jill_escape = nil end");
}

struct Watching;

impl Drop for Watching {
    fn drop(&mut self) {
        let _ = request("/eval if anarchy_jill_input then anarchy_jill_input.finish() end");
    }
}

// activewindow can still name the window behind a layer that took the
// keyboard. While a layer can have it, there is no safe app to type into.
// A held modifier could also combine with a virtual key.
const CHECK: &str = r#"[[BATCH]]j/locked;j/monitors;j/clients;j/layers;j/cursorpos;j/activewindow;/repl local panel = false
for _, layer in ipairs(hl.get_layers()) do
  if layer.mapped and layer.keyboard_interactivity ~= 0 then
    if layer.namespace ~= "anarchy-jill" then return "blocked" end
    panel = true
  end
end
for _, key in ipairs({"Super_L", "Super_R", "Alt_L", "Alt_R", "Control_L", "Control_R", "Shift_L", "Shift_R"}) do
  if hl.is_key_down(key) then return "held" end
end
local presses = anarchy_jill_input and anarchy_jill_input.presses or -1
return (panel and "card " or "clear ") .. presses
"#;

fn view(hub: &Hub, area: Option<Rect>, areas: Option<&Value>, presses: Option<usize>) -> Result<(Target, Point)> {
    if !minds::screen_tools(&hub.home).1 {
        bail!("Using the mouse and keyboard is turned off.");
    }
    let reply = request(CHECK)?;
    let mut values = serde_json::Deserializer::from_str(&reply).into_iter::<Value>();
    let mut read = || -> Result<Value> { Ok(values.next().context("I couldn't check the desktop.")??) };
    if read()?["locked"] != false {
        bail!("I can't use the mouse or keyboard unless the screen is unlocked.");
    }
    let (monitors, clients, layers, cursor, active) = (read()?, read()?, read()?, read()?, read()?);
    let state = reply[values.byte_offset()..].trim();
    if state == "held" && presses.is_some() {
        hub.stop();
    }
    let (panel, count) = state.split_once(' ').context("A panel could have the keyboard or a modifier is down.")?;
    if panel != "clear" && !(panel == "card" && (presses.is_none() || area.is_some())) {
        bail!("I couldn't rule out typing into a panel.");
    }
    if let Some(expected) = presses
        && count.parse::<usize>().ok() != Some(expected)
    {
        hub.stop();
        bail!("The keyboard was used, so I stopped.");
    }
    let pos = |k: &str| cursor[k].as_i64().context("I couldn't find the pointer.");
    Ok((target(&active, &monitors, &clients, &layers, area, areas)?, (pos("x")?, pos("y")?)))
}

// The card holds the keyboard when the user opens it or answers there, and the
// first click elsewhere would only end that. It lets go until this is dropped,
// and lets clicks through in the same commit.
struct Free<'a>(&'a Hub);

impl Drop for Free<'_> {
    fn drop(&mut self) {
        self.0.tell_card(&json!({"type": "hands", "on": false}));
    }
}

fn free_input<'a>(hub: &'a Hub, id: i64) -> Result<Free<'a>> {
    const HAS: &str = r#"/repl for _, layer in ipairs(hl.get_layers()) do
  if layer.mapped and layer.namespace == "anarchy-jill" and layer.keyboard_interactivity ~= 0 then return "card" end
end
return "free""#;
    hub.tell_card(&json!({"type": "hands", "on": true}));
    let free = Free(hub);
    let start = Instant::now();
    while hub.task_id() == Some(id) && start.elapsed() < Duration::from_secs(2) {
        if request(HAS)?.trim() == "free" {
            return Ok(free);
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    bail!("My card kept the keyboard and mouse, so I didn't go on.")
}

// Warren's two protocols, with just the device this step needs. A round trip
// keeps the check for the next event behind delivery of the previous one.
struct Output {
    name: String,
    found: Option<WlOutput>,
}

impl Dispatch<WlRegistry, GlobalListContents> for Output {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<WlOutput, ()> for Output {
    fn event(
        this: &mut Self,
        output: &WlOutput,
        event: wl_output::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if let wl_output::Event::Name { name } = event
            && name == this.name
        {
            this.found = Some(output.clone());
        }
    }
}

delegate_noop!(Output: ignore WlSeat);
delegate_noop!(Output: ZwpVirtualKeyboardManagerV1);
delegate_noop!(Output: ZwpVirtualKeyboardV1);
delegate_noop!(Output: ZwlrVirtualPointerManagerV1);
delegate_noop!(Output: ZwlrVirtualPointerV1);

// Give the virtual keyboard its own symbols for text, so the user's layout
// and clipboard stay as they were. Only numbers go into the keymap.
fn keys(action: &Action) -> Result<(String, Vec<(u32, u32)>)> {
    let mut map = String::from(
        r#"xkb_keymap {
        xkb_keycodes { include "evdev" };
        xkb_types { include "complete" };
        xkb_compatibility { include "complete" };
        xkb_symbols { include "pc+us"
    "#,
    );
    let mut keys = vec![];
    match *action {
        Action::Press(_, code, mods) => keys.push((code, mods)),
        Action::Type(text) => {
            let mut symbols = Vec::new();
            for c in text.replace("\r\n", "\n").chars() {
                let key = match c {
                    '\r' | '\n' => (RETURN, 0),
                    '\t' => (15, 0),
                    ' ' => (57, 0),
                    _ => {
                        if !symbols.contains(&c) {
                            symbols.push(c);
                        }
                        let i = symbols.iter().position(|&s| s == c).unwrap();
                        let code = (2..14)
                            .chain(16..28)
                            .chain(30..41)
                            .chain(44..54)
                            .nth(i / 2)
                            .context("There are too many different letters. Give a shorter piece of text.")?;
                        (code, if i % 2 == 0 { 0 } else { SHIFT })
                    }
                };
                keys.push(key);
            }
            for (i, pair) in symbols.chunks(2).enumerate() {
                let (row, n) = match i {
                    0..=11 => ("AE", i + 1),
                    12..=23 => ("AD", i - 11),
                    24..=34 => ("AC", i - 23),
                    _ => ("AB", i - 34),
                };
                let (a, b) = (pair[0] as u32, *pair.last().unwrap() as u32);
                map += &format!("replace key <{row}{n:02}> {{ type=\"TWO_LEVEL\", [ U{a:04X}, U{b:04X} ] }};\n");
            }
        }
        _ => unreachable!(),
    }
    map += "}; };\0";
    Ok((map, keys))
}

// Only a drag holds anything across a fallible operation.
struct Drag<'a>(&'a ZwlrVirtualPointerV1, &'a Connection, Instant);

impl Drop for Drag<'_> {
    fn drop(&mut self) {
        self.0.button(self.2.elapsed().as_millis() as u32, LEFT, ButtonState::Released);
        self.0.frame();
        let _ = self.1.flush();
    }
}

fn send(hub: &Hub, id: i64, action: &Action, before: &Target) -> Result<()> {
    let _alone = hub.using_hands()?;
    let area = action.area();
    let _free = free_input(hub, id)?;
    let areas = area.map(|_| hub.areas());
    // Open the very display whose windows and lock we checked.
    let lock = std::fs::read_to_string(instance()?.join("hyprland.lock"))?;
    let display = lock.lines().nth(1).context("I couldn't find the Wayland display.")?;
    let path = PathBuf::from(std::env::var("XDG_RUNTIME_DIR")?).join(display);
    let connection = Connection::from_socket(UnixStream::connect(path)?)?;
    let (globals, mut queue) = registry_queue_init::<Output>(&connection)?;
    let handle = queue.handle();
    let seat: WlSeat = globals.bind(&handle, 1..=1, ())?;
    let start = Instant::now();
    let time = || start.elapsed().as_millis() as u32;
    if request(WATCH)?.trim() != "ok" {
        bail!("I couldn't check for keyboard use.");
    }
    let _watching = Watching;
    let mut first = true;
    let mut check = |next: Option<Point>, presses| -> Result<()> {
        if hub.task_id() != Some(id) {
            bail!("The task stopped.");
        }
        let (mut now, cursor) = view(hub, area, areas.as_ref(), Some(presses))
            .context("I couldn't verify the window again, so I didn't go on.")?;
        if !first {
            // Moving the pointer can focus its window. An editor can mark
            // its title as changed after the first letter.
            if area.is_some() && now.front.as_ref() == Some(&before.window) {
                now.front = before.front.clone();
            } else if matches!(action, Action::Type(_)) {
                now.window.title.clone_from(&before.window.title);
                now.front = Some(now.window.clone());
            }
        }
        if &now != before {
            bail!("The window changed, so I didn't go on.");
        }
        hub.pointer(id, cursor, next.unwrap_or(cursor))?;
        first = false;
        Ok(())
    };

    if area.is_none() {
        let (map, keys) = keys(action)?;
        let mut file = tools::unnamed_file()?;
        file.write_all(map.as_bytes())?;
        let manager: ZwpVirtualKeyboardManagerV1 = globals.bind(&handle, 1..=1, ())?;
        let keyboard = manager.create_virtual_keyboard(&seat, &handle, ());
        keyboard.keymap(1, file.as_fd(), map.len() as u32);
        connection.roundtrip()?;
        for (i, (code, mods)) in keys.into_iter().enumerate() {
            check(None, i)?;
            keyboard.modifiers(mods, 0, 0, 0);
            keyboard.key(time(), code, 1);
            keyboard.key(time(), code, 0);
            keyboard.modifiers(0, 0, 0, 0);
            connection.roundtrip()?;
        }
        keyboard.destroy();
    } else {
        let manager: ZwlrVirtualPointerManagerV1 = globals.bind(&handle, 2..=2, ())?;
        let mut output = Output { name: before.output.clone(), found: None };
        globals.contents().with_list(|list| {
            for global in list.iter().filter(|g| g.interface == "wl_output" && g.version >= 4) {
                let _: WlOutput = globals.registry().bind(global.name, 4, &handle, ());
            }
        });
        queue.roundtrip(&mut output)?;
        let output = output.found.context("The screen is gone.")?;
        let pointer = manager.create_virtual_pointer_with_output(Some(&seat), Some(&output), &handle, ());
        let screen = before.screen;
        let motion = |(x, y): Point| -> Result<()> {
            // Aim at the centre of a logical pixel. Hyprland floors cursorpos.
            let x = (x - screen.x) as u32 * 2 + 1;
            let y = (y - screen.y) as u32 * 2 + 1;
            pointer.motion_absolute(time(), x, y, screen.w as u32 * 2, screen.h as u32 * 2);
            pointer.frame();
            connection.roundtrip()?;
            Ok(())
        };
        let (x, y) = match *action {
            Action::Move(p) | Action::Click(p, ..) | Action::Drag(p, _) | Action::Scroll(p, _) => p,
            _ => unreachable!(),
        };
        check(Some((x, y)), 0)?;
        motion((x, y))?;
        match *action {
            Action::Move(_) => check(None, 0)?,
            Action::Click(_, button, twice, _) => {
                let button = match button {
                    "right" => 0x111,
                    "middle" => 0x112,
                    _ => LEFT,
                };
                for _ in 0..if twice { 2 } else { 1 } {
                    check(None, 0)?;
                    pointer.button(time(), button, ButtonState::Pressed);
                    pointer.frame();
                    pointer.button(time(), button, ButtonState::Released);
                    pointer.frame();
                    connection.roundtrip()?;
                }
            }
            Action::Drag(_, (a, b)) => {
                check(None, 0)?;
                pointer.button(time(), LEFT, ButtonState::Pressed);
                pointer.frame();
                let drag = Drag(&pointer, &connection, start);
                connection.roundtrip()?;
                for i in 1..=20 {
                    std::thread::sleep(Duration::from_millis(8));
                    let point = (x + (a - x) * i / 20, y + (b - y) * i / 20);
                    check(Some(point), 0)?;
                    motion(point)?;
                }
                drop(drag);
            }
            Action::Scroll(_, steps) => {
                for _ in 0..steps.abs() {
                    check(None, 0)?;
                    let step = steps.signum();
                    pointer.axis_discrete(time(), Axis::VerticalScroll, 15.0 * f64::from(step), step);
                    pointer.axis_source(AxisSource::Wheel);
                    pointer.frame();
                    connection.roundtrip()?;
                }
            }
            _ => unreachable!(),
        }
        pointer.destroy();
    }
    connection.roundtrip()?;
    Ok(())
}

pub fn act(hub: &Hub, args: &Value) -> Result<String> {
    if !minds::screen_tools(&hub.home).1 {
        bail!("Using the mouse and keyboard is turned off.");
    }
    let _one = USING.try_lock().ok().context("I'm already using the mouse or keyboard.")?;
    let id = hub.task_id().context("There is no task running.")?;
    let action = Action::read(args)?;
    let (before, _) = view(hub, action.area(), None, None)?;
    let window = &before.window;
    let why = format!("{} in {}", action.describe(), tools::shown(&window.class));
    let what = format!("{why}\nWindow: {:?}", window.title);
    if what.chars().count() > 4000 {
        bail!("The action is too long to show on the card.");
    }
    let step = hub.permit(Ask {
        level: action.level(),
        title: "Use the mouse or keyboard?",
        why: &why,
        what: &what,
        note: "This can't be undone.",
    })?;
    match send(hub, id, &action, &before) {
        Ok(()) => step.done("Done.".into()),
        Err(e) => step.failed(e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn both_switches_must_still_be_on() {
        let home = tempfile::tempdir().unwrap();
        let hub = Hub::new(home.path().into(), home.path().into(), std::sync::mpsc::channel().0).unwrap();
        let path = hub.home.join(".config/anarchy/jill.json");
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        let name = "use_mouse_and_keyboard";
        for (screen, hands) in [(true, true), (true, false), (false, true), (false, false)] {
            std::fs::write(&path, json!({"screen": screen, "hands": hands}).to_string()).unwrap();
            let listed = tools::list(false, &hub.home, false).as_array().unwrap().iter().any(|t| t["name"] == name);
            assert_eq!(listed, screen && hands);
            if !listed {
                assert!(tools::call(&hub, name, &json!({})).unwrap_err().to_string().contains("turned off"));
            }
        }
    }

    #[test]
    fn windows_only_the_user_may_use() {
        for window in [
            json!({"class": "Browser", "initialClass": "Bitwarden"}),
            json!({"class": "org.kde.polkit-kde-authentication-agent-1"}),
            json!({"class": "pinentry-qt"}),
            json!({"title": "Enter your password"}),
            json!({"initialTitle": "Authentication Required"}),
            json!({"class": "com.mitchellh.ghostty"}),
            json!({"initialClass": "kitty"}),
            json!({"class": "custom", "tags": ["terminal*"]}),
            json!({"namespace": "anarchy-jill"}),
        ] {
            assert!(refused(&window), "{window}");
        }
        assert!(!refused(&json!({"class": "org.gnome.TextEditor", "title": "Notes"})));
    }

    #[test]
    fn the_pointer_can_be_on_another_window_or_the_card() {
        let monitors =
            json!([{"id": 1, "name": "DP-1", "x": -800, "y": 0, "width": 1200, "height": 900, "scale": 1.5}]);
        let front = json!({"address": "0x1", "stableId": "a", "class": "Files", "title": "Home", "monitor": 1,
                           "visible": true, "acceptsInput": true, "at": [-800, 0], "size": [400, 600]});
        let mut other = front.clone();
        other["address"] = "0x2".into();
        other["stableId"] = "b".into();
        other["at"] = json!([-400, 0]);
        let layers = json!({"DP-1": {"levels": {"2": [], "3": [
            {"namespace": "anarchy-jill", "x": 10, "y": 10, "w": 600, "h": 100}
        ]}}});
        let see = |window: &Value, y, areas| {
            target(&front, &monitors, &json!([front, window]), &layers, Action::Move((-300, y)).area(), Some(&areas))
        };
        let at = |window: &Value, y| see(window, y, Value::Null);
        assert!(at(&other, 40).is_err());
        let hers = |x: i64| json!([{"monitor": "DP-1", "namespace": "anarchy-jill", "areas": [[x, 0, 100, 100]]}]);
        assert!(see(&other, 40, hers(450)).is_err());
        assert!(see(&other, 40, hers(0)).is_ok());
        let before = at(&other, 300).unwrap();
        other["stableId"] = "c".into();
        assert!(at(&other, 300).unwrap() != before);
        other["class"] = "kitty".into();
        assert!(at(&other, 300).is_err());
        assert!(target(&json!({}), &monitors, &json!([front]), &layers, None, None).is_err());
    }

    #[test]
    fn the_window_on_top_gets_the_click() {
        let monitors = json!([{"id": 0, "name": "DP-1", "x": 0, "y": 0, "width": 1000, "height": 1000, "scale": 1.0,
                               "activeWorkspace": {"id": 3, "name": "3"}, "specialWorkspace": {"name": ""}}]);
        let layers = json!({"DP-1": {"levels": {"2": [], "3": []}}});
        let window = |id: &str, workspace: Value, floating: bool, size: i64| {
            json!({"address": id, "stableId": id, "class": id, "title": id, "monitor": 0, "visible": true,
                   "acceptsInput": true, "floating": floating, "fullscreen": 0, "workspace": workspace,
                   "at": [0, 0], "size": [size, size]})
        };
        let here = json!({"id": 3, "name": "3"});
        let app = window("app", here.clone(), false, 1000);
        let hit = |others: Vec<Value>, action: Action| {
            let clients = [vec![app.clone()], others].concat();
            target(&app, &monitors, &json!(clients), &layers, action.area(), Some(&Value::Null)).map(|t| t.window.id)
        };
        let click = || Action::Move((100, 100));
        // Neither another workspace nor a special one that is put away is there.
        let away = vec![
            window("other", json!({"id": 1, "name": "1"}), false, 1000),
            window("console", json!({"name": "special:qconsole"}), true, 1000),
        ];
        assert_eq!(hit(away, click()).unwrap(), "app");
        let dialogs = || vec![window("low", here.clone(), true, 500), window("top", here.clone(), true, 300)];
        assert_eq!(hit(dialogs(), click()).unwrap(), "top");
        assert_eq!(hit(dialogs(), Action::Move((400, 400))).unwrap(), "low");
        assert!(hit(dialogs(), Action::Drag((100, 100), (400, 400))).is_err());
        assert!(hit(vec![window("tiled", here.clone(), false, 500)], click()).is_err());
    }

    #[test]
    fn only_named_keys_and_safe_modifiers() {
        for name in
            ["Super+A", "Meta+L", "Super_L", "Alt+Shift+Control+T", "CTRL+Alt+F1", "XF86Switch_VT_2", "code:133"]
        {
            assert!(combination(name).is_err(), "{name}");
        }
        assert_eq!(combination("Ctrl+Shift+A").unwrap(), (30, CTRL | SHIFT));
    }

    #[test]
    fn sending_asks_even_after_a_yes_for_the_task() {
        for args in [
            json!({"action": "press", "key": "Ctrl+Return"}),
            json!({"action": "press", "key": "KP_Enter"}),
            json!({"action": "press", "key": "enter"}),
            json!({"action": "type", "text": "yes\nno"}),
            json!({"action": "type", "text": "yes\r"}),
            json!({"action": "click", "x": 1, "y": 2, "sends": true}),
        ] {
            assert!(matches!(Action::read(&args).unwrap().level(), Level::Each(_)), "{args}");
        }
        assert_eq!(Action::read(&json!({"action":"click","x":1,"y":2})).unwrap().level(), Level::Major);
        let text = "hello ".repeat(100);
        let args = json!({"action": "type", "text": text});
        let action = Action::read(&args).unwrap();
        assert_eq!(action.level(), Level::Major);
        assert_eq!(action.describe(), format!("Type \"{text}\""));
    }
}
