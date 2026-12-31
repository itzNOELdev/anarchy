//! Face Unlock: see README.md.
pub mod broker;
pub mod camera;
pub mod decide;
pub mod enroll;
pub mod models;
pub mod pam;
pub mod pamfile;
pub mod picture;
pub mod scan;
pub mod seen;
pub mod system;
pub mod wire;

/// How many numbers a face is.
pub const NUMBERS: usize = 128;
