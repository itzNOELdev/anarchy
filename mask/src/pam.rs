//! Checking a password the way the system does, through libpam, which is
//! looked up when it is needed.

use std::ffi::{CString, c_char, c_int, c_void};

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

type Talk = extern "C" fn(c_int, *mut *const Message, *mut *mut Answer, *mut c_void) -> c_int;

#[repr(C)]
struct Conversation {
    talk: Talk,
    with: *mut c_void,
}

const HIDDEN: c_int = 1;
const SHOWN: c_int = 2;
const RHOST: c_int = 4;
const FAILED: c_int = 19;

/// Answers every question with the password.
extern "C" fn answer(
    count: c_int,
    asked: *mut *const Message,
    answers: *mut *mut Answer,
    password: *mut c_void,
) -> c_int {
    if !(1..=32).contains(&count) {
        return FAILED;
    }
    // SAFETY: libpam gives `count` messages, and frees what calloc and strdup
    // give it. `password` is the string `opens` passed in.
    unsafe {
        let all = libc::calloc(count as usize, size_of::<Answer>()) as *mut Answer;
        if all.is_null() {
            return FAILED;
        }
        for i in 0..count as usize {
            if matches!((**asked.add(i)).style, HIDDEN | SHOWN) {
                (*all.add(i)).text = libc::strdup(password as *const c_char);
            }
        }
        *answers = all;
    }
    0
}

/// Whether this password opens for the user with this login file.
pub fn opens(service: &str, user: &str, password: &str) -> bool {
    let (Ok(service), Ok(user), Ok(password)) = (CString::new(service), CString::new(user), CString::new(password))
    else {
        return false;
    };
    // SAFETY: the functions have the types that pam_appl.h gives them, and
    // everything passed in outlives `end`.
    unsafe {
        let library = libc::dlopen(c"libpam.so.0".as_ptr(), libc::RTLD_NOW);
        if library.is_null() {
            eprintln!("mask: there is no libpam");
            return false;
        }
        let find = |name: &std::ffi::CStr| libc::dlsym(library, name.as_ptr());
        let (start, set, authenticate, account, end) = (
            find(c"pam_start"),
            find(c"pam_set_item"),
            find(c"pam_authenticate"),
            find(c"pam_acct_mgmt"),
            find(c"pam_end"),
        );
        if [start, set, authenticate, account, end].iter().any(|f| f.is_null()) {
            return false;
        }
        let start: extern "C" fn(*const c_char, *const c_char, *const Conversation, *mut *mut c_void) -> c_int =
            std::mem::transmute(start);
        let set: extern "C" fn(*mut c_void, c_int, *const c_void) -> c_int = std::mem::transmute(set);
        let authenticate: extern "C" fn(*mut c_void, c_int) -> c_int = std::mem::transmute(authenticate);
        let account: extern "C" fn(*mut c_void, c_int) -> c_int = std::mem::transmute(account);
        let end: extern "C" fn(*mut c_void, c_int) -> c_int = std::mem::transmute(end);

        let conversation = Conversation { talk: answer, with: password.as_ptr() as *mut c_void };
        let mut handle = std::ptr::null_mut();
        if start(service.as_ptr(), user.as_ptr(), &conversation, &mut handle) != 0 {
            return false;
        }
        // From elsewhere, as far as the fingerprint reader is concerned: it
        // would wait for a finger where only the password is asked about.
        set(handle, RHOST, c"mask.invalid".as_ptr().cast());
        let mut says = authenticate(handle, 0);
        if says == 0 {
            says = account(handle, 0);
        }
        end(handle, says);
        says == 0
    }
}
