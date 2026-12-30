//! D-Bus, through systemd's own library, which every Anarchy has.

use anyhow::{Context, Result, bail};
use std::collections::BTreeSet;
use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::os::fd::{BorrowedFd, OwnedFd};
use std::ptr::{null, null_mut};
use std::sync::OnceLock;

type Ptr = *mut c_void;

#[repr(C)]
struct BusError {
    name: *const c_char,
    message: *const c_char,
    need_free: c_int,
}

type Callback = extern "C" fn(Ptr, *mut c_void, *mut BusError) -> c_int;

struct Library {
    open_user: unsafe extern "C" fn(*mut Ptr) -> c_int,
    open_system: unsafe extern "C" fn(*mut Ptr) -> c_int,
    unref: unsafe extern "C" fn(Ptr) -> Ptr,
    new_call: unsafe extern "C" fn(Ptr, *mut Ptr, *const c_char, *const c_char, *const c_char, *const c_char) -> c_int,
    open_container: unsafe extern "C" fn(Ptr, c_char, *const c_char) -> c_int,
    close_container: unsafe extern "C" fn(Ptr) -> c_int,
    append_basic: unsafe extern "C" fn(Ptr, c_char, *const c_void) -> c_int,
    append_array: unsafe extern "C" fn(Ptr, c_char, *const c_void, usize) -> c_int,
    enter_container: unsafe extern "C" fn(Ptr, c_char, *const c_char) -> c_int,
    exit_container: unsafe extern "C" fn(Ptr) -> c_int,
    read_basic: unsafe extern "C" fn(Ptr, c_char, *mut c_void) -> c_int,
    skip: unsafe extern "C" fn(Ptr, *const c_char) -> c_int,
    call: unsafe extern "C" fn(Ptr, Ptr, u64, *mut BusError, *mut Ptr) -> c_int,
    message_unref: unsafe extern "C" fn(Ptr) -> Ptr,
    error_free: unsafe extern "C" fn(*mut BusError),
    match_signal: unsafe extern "C" fn(
        Ptr,
        *mut Ptr,
        *const c_char,
        *const c_char,
        *const c_char,
        *const c_char,
        Callback,
        *mut c_void,
    ) -> c_int,
    process: unsafe extern "C" fn(Ptr, *mut Ptr) -> c_int,
    wait: unsafe extern "C" fn(Ptr, u64) -> c_int,
}

#[allow(clippy::missing_transmute_annotations)]
fn library() -> Result<&'static Library> {
    static LIBRARY: OnceLock<Option<Library>> = OnceLock::new();
    fn load() -> Option<Library> {
        unsafe {
            let handle = libc::dlopen(c"libsystemd.so.0".as_ptr(), libc::RTLD_NOW);
            if handle.is_null() {
                return None;
            }
            macro_rules! get {
                ($name:literal) => {{
                    let found = libc::dlsym(handle, $name.as_ptr());
                    if found.is_null() {
                        return None;
                    }
                    std::mem::transmute(found)
                }};
            }
            Some(Library {
                open_user: get!(c"sd_bus_open_user"),
                open_system: get!(c"sd_bus_open_system"),
                unref: get!(c"sd_bus_flush_close_unref"),
                new_call: get!(c"sd_bus_message_new_method_call"),
                open_container: get!(c"sd_bus_message_open_container"),
                close_container: get!(c"sd_bus_message_close_container"),
                append_basic: get!(c"sd_bus_message_append_basic"),
                append_array: get!(c"sd_bus_message_append_array"),
                enter_container: get!(c"sd_bus_message_enter_container"),
                exit_container: get!(c"sd_bus_message_exit_container"),
                read_basic: get!(c"sd_bus_message_read_basic"),
                skip: get!(c"sd_bus_message_skip"),
                call: get!(c"sd_bus_call"),
                message_unref: get!(c"sd_bus_message_unref"),
                error_free: get!(c"sd_bus_error_free"),
                match_signal: get!(c"sd_bus_match_signal"),
                process: get!(c"sd_bus_process"),
                wait: get!(c"sd_bus_wait"),
            })
        }
    }
    LIBRARY.get_or_init(load).as_ref().context("systemd's library is missing")
}

fn done(what: &str, code: c_int) -> Result<()> {
    if code < 0 {
        bail!("{what}: {}", std::io::Error::from_raw_os_error(-code));
    }
    Ok(())
}

/// A message being written or read.
pub struct Message(Ptr);

impl Drop for Message {
    fn drop(&mut self) {
        if let Ok(library) = library() {
            unsafe { (library.message_unref)(self.0) };
        }
    }
}

impl Message {
    fn open(&self, kind: u8, holds: &CStr) -> Result<()> {
        done("a D-Bus message", unsafe { (library()?.open_container)(self.0, kind as c_char, holds.as_ptr()) })
    }

    fn close(&self) -> Result<()> {
        done("a D-Bus message", unsafe { (library()?.close_container)(self.0) })
    }

    pub fn text(&self, text: &str) -> Result<()> {
        let text = CString::new(text)?;
        done("a D-Bus message", unsafe { (library()?.append_basic)(self.0, b's' as c_char, text.as_ptr().cast()) })
    }

    pub fn yes(&self, value: bool) -> Result<()> {
        let value = c_int::from(value);
        done("a D-Bus message", unsafe { (library()?.append_basic)(self.0, b'b' as c_char, (&raw const value).cast()) })
    }

    fn number(&self, value: u64) -> Result<()> {
        done("a D-Bus message", unsafe { (library()?.append_basic)(self.0, b't' as c_char, (&raw const value).cast()) })
    }

    fn bytes(&self, value: &[u8]) -> Result<()> {
        done("a D-Bus message", unsafe {
            (library()?.append_array)(self.0, b'y' as c_char, value.as_ptr().cast(), value.len())
        })
    }

    /// Into an array, a struct or a variant of the answer. False at its end.
    pub fn enter(&self, kind: u8, holds: &CStr) -> bool {
        library().is_ok_and(|l| unsafe { (l.enter_container)(self.0, kind as c_char, holds.as_ptr()) > 0 })
    }

    pub fn leave(&self) {
        if let Ok(library) = library() {
            unsafe { (library.exit_container)(self.0) };
        }
    }

    pub fn skip(&self, types: &CStr) {
        if let Ok(library) = library() {
            unsafe { (library.skip)(self.0, types.as_ptr()) };
        }
    }

    pub fn read_text(&self) -> Option<String> {
        let mut text: *const c_char = null();
        let read = unsafe { (library().ok()?.read_basic)(self.0, b's' as c_char, (&raw mut text).cast()) };
        (read > 0 && !text.is_null()).then(|| unsafe { CStr::from_ptr(text) }.to_string_lossy().into_owned())
    }

    pub fn read_yes(&self) -> Option<bool> {
        let mut value: c_int = 0;
        let read = unsafe { (library().ok()?.read_basic)(self.0, b'b' as c_char, (&raw mut value).cast()) };
        (read > 0).then_some(value != 0)
    }

    pub fn read_small(&self) -> Option<u32> {
        let mut value: u32 = 0;
        let read = unsafe { (library().ok()?.read_basic)(self.0, b'u' as c_char, (&raw mut value).cast()) };
        (read > 0).then_some(value)
    }
}

pub struct Bus(Ptr);

// Used by one thread at a time.
unsafe impl Send for Bus {}

impl Drop for Bus {
    fn drop(&mut self) {
        if let Ok(library) = library() {
            unsafe { (library.unref)(self.0) };
        }
    }
}

const WAIT_US: u64 = 5_000_000;

impl Bus {
    pub fn user() -> Result<Self> {
        let mut bus = null_mut();
        done("the session's D-Bus", unsafe { (library()?.open_user)(&raw mut bus) })?;
        Ok(Self(bus))
    }

    pub fn system() -> Result<Self> {
        let mut bus = null_mut();
        done("the system's D-Bus", unsafe { (library()?.open_system)(&raw mut bus) })?;
        Ok(Self(bus))
    }

    pub fn call(
        &self,
        [to, path, interface, method]: [&str; 4],
        write: impl FnOnce(&Message) -> Result<()>,
    ) -> Result<Message> {
        let library = library()?;
        let mut message = null_mut();
        let names = [to, path, interface, method].map(|name| CString::new(name).unwrap_or_default());
        let [a, b, c, d] = names.each_ref().map(|name| name.as_ptr());
        done("a D-Bus call", unsafe { (library.new_call)(self.0, &raw mut message, a, b, c, d) })?;
        let message = Message(message);
        write(&message)?;
        let mut error = BusError { name: null(), message: null(), need_free: 0 };
        let mut reply = null_mut();
        let code = unsafe { (library.call)(self.0, message.0, WAIT_US, &raw mut error, &raw mut reply) };
        if code < 0 {
            let said = (!error.message.is_null())
                .then(|| unsafe { CStr::from_ptr(error.message) }.to_string_lossy().into_owned());
            unsafe { (library.error_free)(&raw mut error) };
            bail!("{method}: {}", said.unwrap_or_else(|| std::io::Error::from_raw_os_error(-code).to_string()));
        }
        Ok(Message(reply))
    }

    fn property(&self, [to, path, interface, name]: [&str; 4], holds: &CStr) -> Result<Message> {
        let answer = self.call([to, path, "org.freedesktop.DBus.Properties", "Get"], |message| {
            message.text(interface)?;
            message.text(name)
        })?;
        if !answer.enter(b'v', holds) {
            bail!("{name} is not what it should be");
        }
        Ok(answer)
    }

    pub fn yes_or_no(&self, property: [&str; 4]) -> Result<bool> {
        self.property(property, c"b")?.read_yes().context("no answer")
    }

    pub fn word(&self, property: [&str; 4]) -> Result<String> {
        self.property(property, c"s")?.read_text().context("no answer")
    }

    /// Holds up sleep and shutdown for as long as what it answers is kept.
    pub fn hold_up(&self, why: &str) -> Result<OwnedFd> {
        let login = ["org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "Inhibit"];
        let answer = self.call(login, |message| {
            ["sleep:shutdown", "Backstage", why, "delay"].iter().try_for_each(|word| message.text(word))
        })?;
        let mut fd: c_int = -1;
        done("holding up sleep", unsafe { (library()?.read_basic)(answer.0, b'h' as c_char, (&raw mut fd).cast()) })?;
        // The one in the message goes with it.
        Ok(unsafe { BorrowedFd::borrow_raw(fd) }.try_clone_to_owned()?)
    }

    pub fn stop(&self, unit: &str) -> Result<()> {
        let [to, path, interface] = SYSTEMD;
        self.call([to, path, interface, "StopUnit"], |message| {
            message.text(unit)?;
            message.text("replace")
        })?;
        Ok(())
    }

    /// Calls `heard` for every such signal, for as long as the program runs.
    pub fn on_signal(
        &self,
        path: &str,
        interface: &str,
        name: &str,
        heard: impl FnMut(&Message) + 'static,
    ) -> Result<()> {
        type Heard = Box<dyn FnMut(&Message)>;
        extern "C" fn callback(message: Ptr, heard: *mut c_void, _: *mut BusError) -> c_int {
            let heard = unsafe { &mut *heard.cast::<Heard>() };
            let message = std::mem::ManuallyDrop::new(Message(message));
            heard(&message);
            0
        }
        let heard: *mut Heard = Box::into_raw(Box::new(Box::new(heard)));
        let names = [path, interface, name].map(|name| CString::new(name).unwrap_or_default());
        done("listening on D-Bus", unsafe {
            (library()?.match_signal)(
                self.0,
                null_mut(),
                null(),
                names[0].as_ptr(),
                names[1].as_ptr(),
                names[2].as_ptr(),
                callback,
                heard.cast(),
            )
        })
    }

    /// Waits for signals and hands them on, until the connection ends.
    pub fn listen(&self) -> Result<()> {
        let library = library()?;
        loop {
            let handled = unsafe { (library.process)(self.0, null_mut()) };
            done("listening on D-Bus", handled)?;
            if handled == 0 {
                done("listening on D-Bus", unsafe { (library.wait)(self.0, u64::MAX) })?;
            }
        }
    }
}

/// What a unit may use. `None` is as much as there is.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Limits {
    pub cores: Option<BTreeSet<u32>>,
    /// 100 is what everything has.
    pub weight: Option<u64>,
    /// Of one core, in percent.
    pub processor: Option<u64>,
    /// In bytes. Over it, what the app uses least is put away.
    pub memory: Option<u64>,
    /// In bytes. Taken from others first.
    pub kept_memory: Option<u64>,
}

fn mask(cpus: &BTreeSet<u32>) -> Vec<u8> {
    let mut out = vec![0; cpus.last().map_or(0, |last| *last as usize / 8 + 1)];
    for &cpu in cpus {
        out[cpu as usize / 8] |= 1 << (cpu % 8);
    }
    out
}

const SYSTEMD: [&str; 3] =
    ["org.freedesktop.systemd1", "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager"];

impl Bus {
    /// Sets all of a unit's limits, until it ends.
    pub fn limit(&self, unit: &str, limits: &Limits) -> Result<()> {
        let [to, path, interface] = SYSTEMD;
        self.call([to, path, interface, "SetUnitProperties"], |message| {
            message.text(unit)?;
            message.yes(true)?;
            message.open(b'a', c"(sv)")?;
            message.open(b'r', c"sv")?;
            message.text("AllowedCPUs")?;
            message.open(b'v', c"ay")?;
            message.bytes(&limits.cores.as_ref().map(mask).unwrap_or_default())?;
            message.close()?;
            message.close()?;
            for (name, value) in [
                ("CPUWeight", limits.weight.unwrap_or(u64::MAX)),
                ("CPUQuotaPerSecUSec", limits.processor.map_or(u64::MAX, |percent| percent * 10_000)),
                ("MemoryHigh", limits.memory.unwrap_or(u64::MAX)),
                ("MemoryLow", limits.kept_memory.unwrap_or(0)),
            ] {
                message.open(b'r', c"sv")?;
                message.text(name)?;
                message.open(b'v', c"t")?;
                message.number(value)?;
                message.close()?;
                message.close()?;
            }
            message.close()
        })?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cores_as_bits() {
        assert_eq!(mask(&BTreeSet::from([0, 1, 9])), [0b11, 0b10]);
        assert!(mask(&BTreeSet::new()).is_empty());
    }
}
