//! Replaces each top level `(load "file.lisp")` with the expressions of that file,
//! and `(load-text name "file")` with a `define` of the file's raw text.

use std::collections::HashSet;
use std::path::{Path, PathBuf};

use crate::error::Error;
use crate::reader::read_program;
use crate::value::Value;

/// Finds a file built into the program, like the lisp library. The host sets it.
pub type BuiltInFiles = fn(&Path) -> Option<&'static str>;

static BUILT_IN_FILES: std::sync::RwLock<Option<BuiltInFiles>> = std::sync::RwLock::new(None);

/// Lets `load` read files from the program itself before the disk.
pub fn register_built_in_files(find: BuiltInFiles) {
    *BUILT_IN_FILES.write().unwrap_or_else(|poisoned| poisoned.into_inner()) = Some(find);
}

fn find_built_in_file(path: &Path) -> Option<&'static str> {
    let find = *BUILT_IN_FILES.read().unwrap_or_else(|poisoned| poisoned.into_inner());
    find.and_then(|find| find(path))
}

/// Paths are relative to the file that contains the `load`. One program loads a file only once.
#[derive(Default)]
pub struct Loader {
    loaded_files: HashSet<PathBuf>,
}

impl Loader {
    pub fn load_file(&mut self, path: &Path) -> Result<Vec<Value>, Error> {
        let build_error = |message: String| Error::Load {
            path: path.display().to_string(),
            message,
        };
        let full_path = if find_built_in_file(path).is_some() {
            path.to_path_buf()
        } else {
            path.canonicalize()
                .map_err(|error| build_error(error.to_string()))?
        };
        if !self.loaded_files.insert(full_path) {
            return Ok(Vec::new());
        }
        let source = read_file(path)?;
        let directory = path.parent().unwrap_or(Path::new(""));
        self.load_source(&source, directory)
            .map_err(|error| match error {
                Error::Load { .. } => error,
                other => build_error(other.to_string()),
            })
    }

    pub fn load_source(&mut self, source: &str, directory: &Path) -> Result<Vec<Value>, Error> {
        let mut expressions = Vec::new();
        for expression in read_program(source)? {
            match parse_load_form(&expression) {
                Some(LoadForm::Code(path)) => {
                    expressions.extend(self.load_file(&directory.join(path))?);
                }
                Some(LoadForm::Text(name, path)) => {
                    let text = read_file(&directory.join(path))?;
                    let definition = vec![
                        Value::Symbol("define".into()),
                        name,
                        Value::build_text(&text),
                    ];
                    expressions.push(Value::List(definition.into()));
                }
                None => expressions.push(expression),
            }
        }
        Ok(expressions)
    }
}

enum LoadForm {
    Code(String),
    Text(Value, String),
}

fn parse_load_form(expression: &Value) -> Option<LoadForm> {
    let Value::List(items) = expression else {
        return None;
    };
    match &items.copy_to_vec()[..] {
        [Value::Symbol(form), Value::Text(path)] if &**form == "load" => {
            Some(LoadForm::Code(path.iter().collect()))
        }
        [Value::Symbol(form), name @ Value::Symbol(_), Value::Text(path)]
            if &**form == "load-text" =>
        {
            Some(LoadForm::Text(name.clone(), path.iter().collect()))
        }
        _ => None,
    }
}

fn read_file(path: &Path) -> Result<String, Error> {
    if let Some(text) = find_built_in_file(path) {
        return Ok(text.to_string());
    }
    read_user_file(path)
}

#[cfg(not(target_arch = "wasm32"))]
fn read_user_file(path: &Path) -> Result<String, Error> {
    std::fs::read_to_string(path).map_err(|error| Error::Load {
        path: path.display().to_string(),
        message: error.to_string(),
    })
}

#[cfg(target_arch = "wasm32")]
fn read_user_file(path: &Path) -> Result<String, Error> {
    Err(Error::Load {
        path: path.display().to_string(),
        message: "files are not available in the browser".to_string(),
    })
}
