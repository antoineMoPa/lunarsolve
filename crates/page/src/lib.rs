//! The notebook page, bundled from webui/ by build.rs. A crate of its own, so that editing the
//! page rebuilds only this crate and the app.

pub const PAGE: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/index.html"));
pub const SCRIPT: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/app.js"));
pub const STYLES: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/app.css"));
/// The Samples pane as JSON: [{ group, title, source }].
pub const SAMPLES: &str = include_str!(concat!(env!("OUT_DIR"), "/webui/samples.json"));
