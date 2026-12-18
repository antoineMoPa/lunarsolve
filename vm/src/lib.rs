//! The lunarsolve VM: a small lisp.
//!
//! source text -> reader -> loader -> values -> compiler -> bytecode -> machine
//!
//! It knows numbers (exact fractions), lists, texts and symbols. Other crates register their
//! fast functions (native::register_natives) and built-in files (loader::register_built_in_files).

pub mod bytecode;
pub mod compiler;
pub mod error;
pub mod list;
pub mod loader;
pub mod machine;
pub mod native;
pub mod rational;
pub mod reader;
pub mod value;
