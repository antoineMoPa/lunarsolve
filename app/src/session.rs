//! A running math program with its variables. The prompt and the web page both use it.

use std::sync::atomic::AtomicBool;
use std::sync::Arc;

use lunarsolve_vm::error::Error;
use lunarsolve_library::build_main_path;
use lunarsolve_vm::machine::Machine;
use lunarsolve_plotting::plot::Plot;
use crate::media::Media;
use lunarsolve_vm::value::Value;

pub struct Session {
    machine: Machine,
}

pub enum Output {
    Formula { text: String, latex: String },
    Text(String),
    Plot(Plot),
    Media(Media),
}

/// What one input produced. Outputs from before an error are kept.
pub struct CellResult {
    pub outputs: Vec<Output>,
    pub error: Option<CellError>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct CellError {
    pub message: String,
    /// The name that the program used without defining it.
    pub undefined_name: Option<String>,
}

impl CellError {
    /// Adds how to fix an undefined name.
    pub fn explain(&self) -> String {
        match &self.undefined_name {
            Some(name) => {
                format!(
                    "{}. To calculate with it, write: unknown {name}",
                    self.message
                )
            }
            None => self.message.clone(),
        }
    }
}

impl Session {
    pub fn load_library() -> Result<Self, String> {
        crate::prepare_engine();
        let mut machine = Machine::default();
        machine
            .run_file(&build_main_path())
            .map_err(|error| error.to_string())?;
        let mut session = Session { machine };
        let undocumented = session.list_undocumented_names()?;
        if !undocumented.is_empty() {
            return Err(format!(
                "document these names of the library, with (document ...) in lisp or ## in math: {}",
                undocumented.join(", ")
            ));
        }
        Ok(session)
    }

    /// The functions, values and keywords of the math language that lib/docs.lisp does not
    /// describe. The library refuses to load while there are any.
    pub fn list_undocumented_names(&mut self) -> Result<Vec<String>, String> {
        let read_names = |value: Value| match value {
            Value::List(items) => items
                .iterate_items()
                .map(|item| item.format_for_reading())
                .collect(),
            _ => Vec::new(),
        };
        let documented = read_names(
            self.machine
                .run_expressions(&[Value::List(
                    vec![Value::Symbol("list-documented-names".into())].into(),
                )])
                .map_err(|error| error.to_string())?,
        );
        let keywords = read_names(
            self.machine
                .run_expressions(&[Value::Symbol("documented-keywords".into())])
                .map_err(|error| error.to_string())?,
        );
        let mut names = self.machine.list_defined_globals("math:");
        names.extend(keywords);
        names.retain(|name| !documented.contains(name));
        names.sort();
        names.dedup();
        Ok(names)
    }

    /// Setting the flag stops the running program with an error.
    pub fn get_stop_flag(&self) -> Arc<AtomicBool> {
        self.machine.get_stop_flag()
    }

    /// Calls a function of the lisp library with a text.
    pub fn call_with_text(&mut self, function: &str, text: &str) -> Result<Value, CellError> {
        let call = vec![Value::Symbol(function.into()), Value::build_text(text)];
        self.machine
            .run_expressions(&[Value::List(call.into())])
            .map_err(|error| {
                let message = match error {
                    Error::Run(message) => message,
                    other => other.to_string(),
                };
                let undefined_name = message.strip_suffix(" is not defined").map(str::to_string);
                CellError {
                    message,
                    undefined_name,
                }
            })
    }

    /// The entries of lib/docs.lisp: (name group signature summary parameters example).
    pub fn list_symbol_docs(&mut self) -> Result<Value, String> {
        self.machine
            .run_expressions(&[Value::List(
                vec![Value::Symbol("list-symbol-docs".into())].into(),
            )])
            .map_err(|error| error.to_string())
    }

    pub fn needs_more_lines(&mut self, source: &str) -> bool {
        self.call_with_text("needs-more-lines", source) == Ok(Value::Boolean(true))
    }

    /// Empty lines separate the cells of a program, except inside a block.
    pub fn split_into_cells(&mut self, program: &str) -> Vec<String> {
        let mut cells = Vec::new();
        let mut cell = String::new();
        for line in program.lines() {
            let is_end = line.trim().is_empty();
            if is_end && !cell.is_empty() && !self.needs_more_lines(&cell) {
                cells.push(std::mem::take(&mut cell).trim_end().to_string());
            } else if !(is_end && cell.is_empty()) {
                cell.push_str(line);
                cell.push('\n');
            }
        }
        if !cell.is_empty() {
            cells.push(cell.trim_end().to_string());
        }
        cells
    }

    /// Runs statements and collects what they show, instead of printing it.
    pub fn run_cell(&mut self, source: &str) -> CellResult {
        let mut error = self.call_with_text("run-cell", source).err();
        let collected = self
            .machine
            .run_expressions(&[Value::Symbol("cell-outputs".into())]);
        let mut outputs = Vec::new();
        if let Ok(Value::List(items)) = collected {
            // The newest comes first.
            for item in items.copy_to_vec().iter().rev() {
                match read_output(item) {
                    Ok(output) => outputs.push(output),
                    Err(message) => {
                        error.get_or_insert(CellError {
                            message,
                            undefined_name: None,
                        });
                    }
                }
            }
        }
        CellResult { outputs, error }
    }
}

/// Reads (text "..."), (formula "text" "latex") or (plot ...).
fn read_output(value: &Value) -> Result<Output, String> {
    let Value::List(items) = value else {
        return Err(format!("unknown output {value}"));
    };
    match &items.copy_to_vec()[..] {
        [Value::Symbol(kind), text] if &**kind == "text" => {
            Ok(Output::Text(text.format_for_reading()))
        }
        [Value::Symbol(kind), text, latex] if &**kind == "formula" => Ok(Output::Formula {
            text: text.format_for_reading(),
            latex: latex.format_for_reading(),
        }),
        [Value::Symbol(kind), ..] if matches!(&**kind, "image" | "sound" | "life" | "bitplot" | "quantum"
            | "schematic" | "scope" | "scope-signals" | "constellation" | "part" | "probe" | "wave") => {
            Media::read_value(value).map(Output::Media)
        }
        _ => Plot::read_value(value).map(Output::Plot),
    }
}
