use thiserror::Error;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ErrorKind {
    Runtime,
    Usage,
    Cancelled,
}

impl ErrorKind {
    pub const fn exit_code(self) -> i32 {
        match self {
            Self::Runtime => 1,
            Self::Usage => 2,
            Self::Cancelled => 143,
        }
    }
}

#[derive(Debug, Error)]
#[error("{message}")]
pub struct TetherError {
    pub kind: ErrorKind,
    pub message: String,
}

impl TetherError {
    pub fn runtime(msg: impl Into<String>) -> Self {
        Self {
            kind: ErrorKind::Runtime,
            message: msg.into(),
        }
    }

    pub fn usage(msg: impl Into<String>) -> Self {
        Self {
            kind: ErrorKind::Usage,
            message: msg.into(),
        }
    }

    pub fn cancelled(msg: impl Into<String>) -> Self {
        Self {
            kind: ErrorKind::Cancelled,
            message: msg.into(),
        }
    }

    pub const fn exit_code(&self) -> i32 {
        self.kind.exit_code()
    }
}

pub type Result<T> = std::result::Result<T, TetherError>;

impl From<zbus::Error> for TetherError {
    fn from(e: zbus::Error) -> Self {
        Self::runtime(e.to_string())
    }
}

impl From<zbus::fdo::Error> for TetherError {
    fn from(e: zbus::fdo::Error) -> Self {
        Self::runtime(e.to_string())
    }
}

impl From<zbus::zvariant::Error> for TetherError {
    fn from(e: zbus::zvariant::Error) -> Self {
        Self::runtime(e.to_string())
    }
}

impl From<std::io::Error> for TetherError {
    fn from(e: std::io::Error) -> Self {
        Self::runtime(e.to_string())
    }
}
