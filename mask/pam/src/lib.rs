//! Asks for a face in `sudo`, prompts and the login. It goes before the
//! password's lines and is never in their way: whatever goes wrong here is
//! "ignore", and the password is asked for as ever.
//!
//! It asks once. An empty answer looks at the camera; a typed one is the
//! password, handed on to the lines after it.

use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::time::Duration;

const SUCCESS: c_int = 0;
const IGNORE: c_int = 25;
const SERVICE: c_int = 1;
const CONV: c_int = 5;
const AUTHTOK: c_int = 6;
const HIDDEN: c_int = 1;
const INFO: c_int = 4;
const HELPER: &str = "/run/anarchy/mask.sock";

#[repr(C)]
struct Message {
    style: c_int,
    text: *const c_char,
}

#[repr(C)]
struct Answer {
    text: *mut c_char,
    code: c_int,
}

#[repr(C)]
struct Conversation {
    talk: Option<extern "C" fn(c_int, *mut *const Message, *mut *mut Answer, *mut c_void) -> c_int>,
    with: *mut c_void,
}

unsafe extern "C" {
    fn pam_get_item(handle: *const c_void, item: c_int, to: *mut *const c_void) -> c_int;
    fn pam_set_item(handle: *mut c_void, item: c_int, from: *const c_void) -> c_int;
    fn pam_get_user(handle: *mut c_void, to: *mut *const c_char, prompt: *const c_char) -> c_int;
    fn pam_set_data(
        handle: *mut c_void,
        name: *const c_char,
        data: *mut c_void,
        clean: Option<extern "C" fn(*mut c_void, *mut c_void, c_int)>,
    ) -> c_int;
    fn pam_get_data(handle: *const c_void, name: *const c_char, to: *mut *const c_void) -> c_int;
}

/// What a login file is for, or None for one that isn't ours to help with.
fn purpose(service: &str) -> Option<&'static str> {
    match service {
        "sudo" | "sudo-i" => Some("sudo"),
        "polkit-1" => Some("prompt"),
        "greetd" => Some("login"),
        _ => None,
    }
}

/// Only names that need no escaping in the question.
fn plain(user: &str) -> bool {
    !user.is_empty() && user.len() < 64 && user.chars().all(|c| c.is_ascii_alphanumeric() || "._-$@".contains(c))
}

/// The value of a key in one of the helper's flat answers.
fn value<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    line.split_once(&format!("\"{key}\":\""))?.1.split('"').next()
}

fn said(line: &str) -> &'static str {
    match value(line, "why") {
        Some("not-recognized") => "Not recognized.",
        Some("eyes-closed") => "Your eyes were closed.",
        Some("look-here") => "You weren't looking at the screen.",
        Some("too-dark") => "It is too dark for the camera.",
        Some("too-far") => "You are too far from the camera.",
        Some("no-face") => "The camera saw nobody.",
        Some("more-than-one") => "More than one person is in the picture.",
        Some("camera-busy") => "Another app is using the camera.",
        Some("camera-missing") => "The camera isn't there.",
        Some("locked-out") => "Too many tries. Face Unlock is off for a while.",
        _ => "Face Unlock didn't work.",
    }
}

/// The helper's last answer.
fn ask(question: &str, wait: u64) -> Option<String> {
    let mut helper = UnixStream::connect(HELPER).ok()?;
    helper.set_read_timeout(Some(Duration::from_secs(wait))).ok()?;
    helper.set_write_timeout(Some(Duration::from_secs(2))).ok()?;
    helper.write_all(question.as_bytes()).ok()?;
    let mut last = None;
    for line in BufReader::new(helper).lines() {
        last = Some(line.ok()?);
    }
    last
}

struct Pam(*mut c_void);

impl Pam {
    fn text(&self, item: c_int) -> Option<String> {
        let mut at = std::ptr::null();
        // SAFETY: libpam sets `at` to a string of its own, or leaves it.
        unsafe {
            if pam_get_item(self.0, item, &mut at) != SUCCESS || at.is_null() {
                return None;
            }
            CStr::from_ptr(at.cast()).to_str().ok().map(Into::into)
        }
    }

    fn user(&self) -> Option<String> {
        let mut at = std::ptr::null();
        // SAFETY: as above.
        unsafe {
            if pam_get_user(self.0, &mut at, std::ptr::null()) != SUCCESS || at.is_null() {
                return None;
            }
            CStr::from_ptr(at).to_str().ok().map(Into::into)
        }
    }

    /// Says something, or asks. What is typed never becomes a string of ours:
    /// `with` gets it in place, and it is wiped before it is freed.
    fn talk(&self, style: c_int, text: &str, with: &mut dyn FnMut(*const c_char)) -> Option<()> {
        let mut at = std::ptr::null();
        let text = CString::new(text).ok()?;
        // SAFETY: the conversation is the program's, called as pam_conv(3)
        // says, and its answer is ours to free.
        unsafe {
            if pam_get_item(self.0, CONV, &mut at) != SUCCESS || at.is_null() {
                return None;
            }
            let conversation = &*(at as *const Conversation);
            let message = Message { style, text: text.as_ptr() };
            let (mut one, mut answer) = (&raw const message, std::ptr::null_mut());
            if conversation.talk?(1, &mut one, &mut answer, conversation.with) != SUCCESS || answer.is_null() {
                return None;
            }
            let typed = (*answer).text;
            if !typed.is_null() {
                with(typed);
                libc::explicit_bzero(typed.cast(), libc::strlen(typed));
                libc::free(typed.cast());
            }
            libc::free(answer.cast());
        }
        Some(())
    }

    fn look(&self) -> Option<c_int> {
        let (r#for, user) = (purpose(&self.text(SERVICE)?)?, self.user()?);
        if !plain(&user) {
            return None;
        }
        // A second line of ours, or another try after a wrong password: once is
        // enough, and then it is the password's turn.
        if !self.first() {
            return None;
        }
        let question = |r#do: &str| format!("{{\"do\":\"{do}\",\"for\":\"{for}\",\"user\":\"{user}\"}}\n");
        // Asked before anything is said, so where it is off nobody notices.
        if value(&ask(&question("ready"), 5)?, "state") != Some("ready") {
            return None;
        }
        let mut empty = false;
        let mut hand_on = |typed: *const c_char| {
            // SAFETY: `talk` gives a string, and libpam copies it.
            unsafe {
                empty = *typed == 0;
                if !empty {
                    pam_set_item(self.0, AUTHTOK, typed.cast());
                }
            }
        };
        self.talk(HIDDEN, "Press Enter and look at the camera, or type your password: ", &mut hand_on)?;
        if !empty {
            return None;
        }
        let answer = ask(&question("look"), 25).unwrap_or_default();
        if value(&answer, "state") == Some("found") {
            self.note(c"mask-face");
            return Some(SUCCESS);
        }
        let _ = self.talk(INFO, said(&answer), &mut |_| {});
        None
    }

    fn first(&self) -> bool {
        let first = !self.noted(c"mask-asked");
        self.note(c"mask-asked");
        first
    }

    fn note(&self, name: &CStr) {
        // SAFETY: only that it is there counts, and it is never followed.
        unsafe { pam_set_data(self.0, name.as_ptr(), std::ptr::dangling_mut(), None) };
    }

    fn noted(&self, name: &CStr) -> bool {
        let mut at = std::ptr::null();
        // SAFETY: as above.
        unsafe { pam_get_data(self.0, name.as_ptr(), &mut at) == SUCCESS && !at.is_null() }
    }

    /// After somebody was let in without a face, they typed the password, which
    /// ends a lockout and starts the week again.
    fn password_used(&self) -> Option<()> {
        purpose(&self.text(SERVICE)?)?;
        let user = self.user()?;
        if self.noted(c"mask-asked") && !self.noted(c"mask-face") && plain(&user) {
            ask(&format!("{{\"do\":\"used\",\"user\":\"{user}\"}}\n"), 3)?;
        }
        Some(())
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn pam_sm_authenticate(handle: *mut c_void, _: c_int, _: c_int, _: *mut *const c_char) -> c_int {
    catch_unwind(AssertUnwindSafe(|| Pam(handle).look())).ok().flatten().unwrap_or(IGNORE)
}

#[unsafe(no_mangle)]
pub extern "C" fn pam_sm_setcred(_: *mut c_void, _: c_int, _: c_int, _: *mut *const c_char) -> c_int {
    IGNORE
}

#[unsafe(no_mangle)]
pub extern "C" fn pam_sm_acct_mgmt(handle: *mut c_void, _: c_int, _: c_int, _: *mut *const c_char) -> c_int {
    let _ = catch_unwind(AssertUnwindSafe(|| Pam(handle).password_used()));
    IGNORE
}
