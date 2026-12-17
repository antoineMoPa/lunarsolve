use std::fmt;

#[derive(Debug, Clone, PartialEq)]
pub enum Error {
    /// The source stops in the middle of an expression. The REPL then asks for another line.
    UnfinishedSource,
    Read {
        line: usize,
        column: usize,
        message: String,
    },
    Compile(String),
    Run(String),
    /// A file that `load` could not read.
    Load {
        path: String,
        message: String,
    },
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match self {
            Error::UnfinishedSource => write!(f, "read error: a ( or a \" is never closed"),
            Error::Read {
                line,
                column,
                message,
            } => {
                write!(f, "read error at {line}:{column}: {message}")
            }
            Error::Compile(message) => write!(f, "compile error: {message}"),
            Error::Run(message) => write!(f, "run error: {message}"),
            Error::Load { path, message } => write!(f, "{path}: {message}"),
        }
    }
}

impl std::error::Error for Error {}
