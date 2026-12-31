//! Everything the helper hears of, each from a thread of its own. Nothing here asks again
//! and again: every one of them waits to be told.

use crate::bus::Bus;
use crate::{hypr, senses, settings, unit};
use anyhow::{Context, Result, bail};
use serde_json::Value;
use std::collections::{BTreeMap, BTreeSet};
use std::ffi::CString;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::time::Duration;
use std::{fs, thread};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_registry::WlRegistry, wl_seat::WlSeat};
use wayland_client::{Connection, Dispatch, QueueHandle, delegate_noop, event_created_child};
use wayland_protocols::ext::data_control::v1::client::ext_data_control_device_v1::{self, ExtDataControlDeviceV1};
use wayland_protocols::ext::data_control::v1::client::ext_data_control_manager_v1::ExtDataControlManagerV1;
use wayland_protocols::ext::data_control::v1::client::ext_data_control_offer_v1::ExtDataControlOfferV1;
use wayland_protocols::ext::idle_notify::v1::client::ext_idle_notification_v1::{self, ExtIdleNotificationV1};
use wayland_protocols::ext::idle_notify::v1::client::ext_idle_notifier_v1::ExtIdleNotifierV1;

pub type Media = BTreeMap<String, BTreeSet<&'static str>>;

pub enum Event {
    /// Windows moved, or another one is in use.
    Desktop,
    /// A window wants to be looked at.
    Urgent(String),
    /// Units came or went.
    Units,
    Media(Media),
    Copied,
    Idle(bool),
    Power {
        battery: bool,
        saver: bool,
    },
    Settings,
    /// The computer is about to sleep or go off, and waits for the answer. Or it is back.
    Leaving(Option<Sender<()>>),
    Asked {
        from: u64,
        what: Value,
        answer: Sender<String>,
    },
    /// Whoever was connected isn't any more.
    Gone(u64),
    Stop,
}

/// Keeps something going that ends when what it listens to does.
fn again(name: &'static str, mut run: impl FnMut() -> Result<()> + Send + 'static) {
    thread::spawn(move || {
        let mut said = String::new();
        loop {
            if let Err(problem) = run() {
                let problem = format!("{problem:#}");
                if problem != said {
                    eprintln!("{name}: {problem}");
                    said = problem;
                }
            }
            thread::sleep(Duration::from_secs(3));
        }
    });
}

/// `SIGTERM` and `SIGINT`, before any other thread is started.
pub fn stopping(tell: Sender<Event>) {
    unsafe {
        let mut set = std::mem::zeroed();
        libc::sigemptyset(&raw mut set);
        libc::sigaddset(&raw mut set, libc::SIGTERM);
        libc::sigaddset(&raw mut set, libc::SIGINT);
        libc::pthread_sigmask(libc::SIG_BLOCK, &raw const set, std::ptr::null_mut());
        thread::spawn(move || {
            let mut which = 0;
            libc::sigwait(&raw const set, &raw mut which);
            let _ = tell.send(Event::Stop);
        });
    }
}

pub fn desktop(tell: Sender<Event>) {
    again("Hyprland", move || {
        let _ = tell.send(Event::Desktop);
        let came = hypr::listen(|name, rest| {
            // What comes often and moves nothing.
            const QUIET: [&str; 9] = [
                "windowtitle",
                "windowtitlev2",
                "activewindow",
                "activelayout",
                "submap",
                "openlayer",
                "closelayer",
                "custom",
                "screencast",
            ];
            if name == "urgent" {
                let _ = tell.send(Event::Urgent(rest.to_owned()));
            } else if !QUIET.contains(&name) {
                let _ = tell.send(Event::Desktop);
            }
        });
        let _ = tell.send(Event::Desktop);
        came
    });
}

pub fn media(tell: Sender<Event>) {
    again("PipeWire", move || {
        let mut command = Command::new("pw-dump");
        command.arg("-m").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null());
        // It would listen on by itself if this helper were killed.
        unsafe {
            command.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
                Ok(())
            })
        };
        let mut child = command.spawn().context("pw-dump")?;
        let out = child.stdout.take().context("pw-dump")?;
        let mut all: BTreeMap<u64, Value> = BTreeMap::new();
        let mut last = Media::new();
        for part in serde_json::Deserializer::from_reader(std::io::BufReader::new(out)).into_iter::<Value>() {
            let Ok(Value::Array(changes)) = part else { break };
            for mut change in changes {
                let Some(id) = change["id"].as_u64() else { continue };
                let kind = change["type"].as_str().unwrap_or_default();
                if change["info"].is_null() {
                    all.remove(&id);
                } else if kind.ends_with(":Client") || kind.ends_with(":Node") {
                    // Only what is asked about is kept of it.
                    if let Some(info) = change["info"].as_object_mut() {
                        info.retain(|name, _| name == "props" || name == "state");
                    }
                    all.insert(id, change);
                }
            }
            let mut media = Media::new();
            for (pid, what) in senses::parse_media(&Value::Array(all.values().cloned().collect())) {
                if let Some(unit) = unit::of_process(pid) {
                    media.entry(unit).or_default().insert(what);
                }
            }
            if media != last {
                last.clone_from(&media);
                let _ = tell.send(Event::Media(media));
            }
        }
        let _ = child.kill();
        let _ = child.wait();
        Ok(())
    });
}

const UPOWER: [&str; 4] = ["org.freedesktop.UPower", "/org/freedesktop/UPower", "org.freedesktop.UPower", "OnBattery"];
const PROFILES: [&str; 4] = [
    "org.freedesktop.UPower.PowerProfiles",
    "/org/freedesktop/UPower/PowerProfiles",
    "org.freedesktop.UPower.PowerProfiles",
    "ActiveProfile",
];

pub fn power(tell: Sender<Event>) {
    again("The system's D-Bus", move || {
        let bus = Bus::system()?;
        let asking = std::rc::Rc::new(Bus::system()?);
        for path in [UPOWER[1], PROFILES[1]] {
            let (asking, tell) = (asking.clone(), tell.clone());
            bus.on_signal(path, "org.freedesktop.DBus.Properties", "PropertiesChanged", move |_| {
                let _ = tell.send(power_now(&asking));
            })?;
        }
        let _ = tell.send(power_now(&asking));
        for signal in ["PrepareForSleep", "PrepareForShutdown"] {
            let (asking, tell) = (asking.clone(), tell.clone());
            let why = "Waking the apps that are paused, so they can save";
            let mut hold = asking.hold_up(why).ok();
            bus.on_signal("/org/freedesktop/login1", "org.freedesktop.login1.Manager", signal, move |message| {
                if message.read_yes() == Some(true) {
                    let (done, wait) = channel();
                    let _ = tell.send(Event::Leaving(Some(done)));
                    let _ = wait.recv_timeout(Duration::from_secs(3));
                    drop(hold.take());
                } else {
                    let _ = tell.send(Event::Leaving(None));
                    hold = asking.hold_up(why).ok();
                }
                let _ = &hold;
            })?;
        }
        bus.listen()
    });
}

fn power_now(bus: &Bus) -> Event {
    Event::Power {
        battery: bus.yes_or_no(UPOWER).unwrap_or(false),
        saver: bus.word(PROFILES).is_ok_and(|p| p == "power-saver"),
    }
}

/// Calls `changed` once, and then when anything in these folders is made, replaced or removed, until it answers false.
fn folders(paths: &[PathBuf], mut changed: impl FnMut(&str) -> bool) -> Result<()> {
    let fd = unsafe { libc::inotify_init1(libc::IN_CLOEXEC) };
    if fd < 0 {
        return Err(std::io::Error::last_os_error()).context("inotify");
    }
    let mut file = unsafe { <fs::File as std::os::fd::FromRawFd>::from_raw_fd(fd) };
    let what = libc::IN_CREATE | libc::IN_DELETE | libc::IN_MOVED_TO | libc::IN_MOVED_FROM | libc::IN_CLOSE_WRITE;
    for path in paths {
        let name = CString::new(path.as_os_str().as_bytes())?;
        if unsafe { libc::inotify_add_watch(fd, name.as_ptr(), what) } < 0 {
            bail!("{} can't be watched", path.display());
        }
    }
    // Asked once before anything is heard, for what happened until the watch was set.
    if !changed("") {
        return Ok(());
    }
    let mut buffer = [0u8; 4096];
    loop {
        let read = std::io::Read::read(&mut file, &mut buffer)?;
        let mut at = 0;
        while at + 16 <= read {
            let size =
                u32::from_ne_bytes([buffer[at + 12], buffer[at + 13], buffer[at + 14], buffer[at + 15]]) as usize;
            let name = buffer.get(at + 16..at + 16 + size).unwrap_or_default();
            if !changed(std::str::from_utf8(name).unwrap_or_default().trim_end_matches('\0')) {
                return Ok(());
            }
            at += 16 + size;
        }
    }
}

/// Apps get units of their own as they start, and some of them for every tab.
pub fn units(tell: Sender<Event>, slice: String) {
    again("The units", move || {
        let root = Path::new("/sys/fs/cgroup").join(&slice);
        let mut all = vec![root.clone()];
        let mut at = 0;
        while let Some(path) = all.get(at).cloned() {
            let inside = fs::read_dir(path).into_iter().flatten().flatten().map(|entry| entry.path());
            all.extend(inside.filter(|path| path.extension().is_some_and(|end| end == "slice")));
            at += 1;
        }
        let _ = tell.send(Event::Units);
        // A new slice has to be listened to as well, so it starts over.
        folders_until_slice(&all, &tell)
    });
}

fn folders_until_slice(paths: &[PathBuf], tell: &Sender<Event>) -> Result<()> {
    let (heard, names) = channel::<String>();
    let paths = paths.to_vec();
    thread::spawn(move || folders(&paths, |name| name.is_empty() || heard.send(name.to_owned()).is_ok()));
    for name in names {
        let _ = tell.send(Event::Units);
        if name.ends_with(".slice") {
            break;
        }
    }
    Ok(())
}

pub fn settings(tell: Sender<Event>) {
    again("The settings", move || {
        let file = settings::file();
        let folder = file.parent().context("no folder")?.to_owned();
        until_there(&folder)?;
        // They may have come with the folder.
        let _ = tell.send(Event::Settings);
        folders(&[folder], |name| {
            if name == "backstage.json" {
                let _ = tell.send(Event::Settings);
            }
            true
        })
    });
}

/// Waits for a folder that nobody has needed yet, without making it: a new user's home stays as it is until they change
/// something.
fn until_there(folder: &Path) -> Result<()> {
    while !folder.is_dir() {
        let above = folder.ancestors().find(|path| path.is_dir()).context("no folder")?.to_owned();
        let next = folder.ancestors().take_while(|path| *path != above).last().unwrap_or(folder).to_owned();
        folders(&[above], |_| !next.is_dir())?;
    }
    Ok(())
}

struct Input {
    tell: Sender<Event>,
    /// The first one only says what was copied before.
    before: bool,
}

/// Whether anyone is there, and what is copied. `idle_after` sends another time to wait.
pub fn input(tell: Sender<Event>, idle_after: Receiver<u32>) {
    let mut wait = 0;
    again("Wayland", move || {
        if wait == 0 {
            wait = idle_after.recv().unwrap_or(120);
        }
        let connection = Connection::connect_to_env()?;
        let (globals, mut queue) = registry_queue_init::<Input>(&connection)?;
        let handle = queue.handle();
        let seat: WlSeat = globals.bind(&handle, 1..=1, ())?;
        let notifier: ExtIdleNotifierV1 = globals.bind(&handle, 1..=1, ())?;
        let copies: Option<ExtDataControlManagerV1> = globals.bind(&handle, 1..=1, ()).ok();
        let _device = copies.map(|copies| copies.get_data_device(&seat, &handle, ()));
        let mut input = Input { tell: tell.clone(), before: true };
        let mut idle = notifier.get_idle_notification(wait * 1000, &seat, &handle, ());
        loop {
            queue.flush()?;
            queue.dispatch_pending(&mut input)?;
            if let Some(another) = idle_after.try_iter().last().filter(|another| *another != wait) {
                wait = another;
                idle.destroy();
                idle = notifier.get_idle_notification(wait * 1000, &seat, &handle, ());
            }
            queue.blocking_dispatch(&mut input)?;
        }
    });
}

impl Dispatch<ExtIdleNotificationV1, ()> for Input {
    fn event(
        input: &mut Self,
        _: &ExtIdleNotificationV1,
        event: ext_idle_notification_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let _ = input.tell.send(Event::Idle(matches!(event, ext_idle_notification_v1::Event::Idled)));
    }
}

impl Dispatch<ExtDataControlDeviceV1, ()> for Input {
    fn event(
        input: &mut Self,
        _: &ExtDataControlDeviceV1,
        event: ext_data_control_device_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            ext_data_control_device_v1::Event::Selection { id } => {
                if !std::mem::take(&mut input.before) && id.is_some() {
                    let _ = input.tell.send(Event::Copied);
                }
                if let Some(offer) = id {
                    offer.destroy();
                }
            }
            ext_data_control_device_v1::Event::PrimarySelection { id: Some(offer) } => offer.destroy(),
            _ => {}
        }
    }

    event_created_child!(Input, ExtDataControlDeviceV1, [
        ext_data_control_device_v1::EVT_DATA_OFFER_OPCODE => (ExtDataControlOfferV1, ()),
    ]);
}

impl Dispatch<WlRegistry, GlobalListContents> for Input {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: wayland_client::protocol::wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

delegate_noop!(Input: ignore WlSeat);
delegate_noop!(Input: ExtIdleNotifierV1);
delegate_noop!(Input: ExtDataControlManagerV1);
delegate_noop!(Input: ignore ExtDataControlOfferV1);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_missing_folder_is_waited_for_and_never_made() {
        let home = tempfile::tempdir().unwrap();
        let folder = home.path().join(".config/reynard");
        let (tell, told) = channel();
        let wanted = folder.clone();
        thread::spawn(move || tell.send(until_there(&wanted).is_ok()));
        assert!(told.recv_timeout(Duration::from_millis(300)).is_err());
        assert!(!home.path().join(".config").exists());
        fs::create_dir(home.path().join(".config")).unwrap();
        assert!(told.recv_timeout(Duration::from_millis(300)).is_err());
        fs::create_dir(&folder).unwrap();
        assert_eq!(told.recv_timeout(Duration::from_secs(5)), Ok(true));
    }
}
