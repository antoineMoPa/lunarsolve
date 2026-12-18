//! Runs the test cases written in lisp: tests/math/*.lisp and tests/vm/*.lisp.
//!
//! Lisp cannot catch a failure yet, so this runner reads each file as data and runs one case at a
//! time. It knows no case itself. A file holds these forms, in order:
//!
//!   (group "solves polynomials")        starts a new machine, and names the cases that follow
//!   (math "unknown x")                  runs math source, and ignores its result
//!   (math "solve(x^2 == 4)" "[-2, 2]")  runs math source, and expects that text or error
//!   (lisp "(+ 1 2)" "3")                runs lisp source on a new machine, expects its value
//!   (lisp "(define a 1)")               runs lisp source on the file's machine
//!   (lisp-here "a" "1")                 runs lisp source on the file's machine, expects its value
//!   (math-contains "1 // 0" "divide by 0")   expects the text or error to contain that part
//!   (lisp-contains "(f)" "expects")     the same for lisp source, on a new machine
//!   (latex "x^2/2" "\\frac{x^{2}}{2}") runs math source as a notebook cell, expects the LaTeX of
//!                                       its last output
//!
//! In tests/math a new machine has lib/math.lisp loaded; in tests/vm it is empty. Files run in
//! parallel.

use std::fs;
use std::path::{Path, PathBuf};

use lunarsolve::error::Error;
use lunarsolve::loader::Loader;
use lunarsolve::machine::Machine;
use lunarsolve::value::Value;

fn run_math_text(machine: &mut Machine, text: &str) -> String {
    let call = vec![Value::Symbol("run-math".into()), Value::build_text(text)];
    match machine.run_expressions(&[Value::List(call.into())]) {
        Ok(value) => value.format_for_reading(),
        Err(Error::Run(message)) => message,
        Err(error) => error.to_string(),
    }
}

fn run_lisp_text(machine: &mut Machine, source: &str) -> String {
    match machine.run_source(source) {
        Ok(value) => value.to_string(),
        Err(error) => error.to_string(),
    }
}

/// The LaTeX of the last output of a notebook cell, or the error.
fn run_latex_text(machine: &mut Machine, source: &str) -> String {
    let code = format!(
        "(do (run-cell {}) (if (is-empty cell-outputs) \"shows nothing\" (get-third (first cell-outputs))))",
        Value::build_text(source)
    );
    match machine.run_source(&code) {
        Ok(value) => value.format_for_reading(),
        Err(Error::Run(message)) => message,
        Err(error) => error.to_string(),
    }
}

fn read_text(value: &Value) -> Option<String> {
    match value {
        Value::Text(characters) => Some(characters.iter().collect()),
        _ => None,
    }
}

/// The case files of a folder, sorted by name.
fn list_case_files(folder: &str) -> Vec<PathBuf> {
    let directory = Path::new(env!("CARGO_MANIFEST_DIR")).join("../tests").join(folder);
    let mut files: Vec<PathBuf> = fs::read_dir(&directory)
        .unwrap_or_else(|error| panic!("cannot read {}: {error}", directory.display()))
        .map(|entry| entry.unwrap().path())
        .filter(|path| path.extension().is_some_and(|extension| extension == "lisp"))
        .collect();
    files.sort();
    files
}

/// Runs one file, and returns its failures.
fn run_case_file(path: &Path, start_machine: fn() -> Machine) -> Vec<String> {
    let forms = Loader::default()
        .load_file(path)
        .unwrap_or_else(|error| panic!("cannot read {}: {error}", path.display()));
    let name = path.file_name().unwrap().to_string_lossy().to_string();
    let mut machine = start_machine();
    let mut group = String::new();
    let mut failures = Vec::new();
    for form in &forms {
        let Value::List(list) = form else {
            failures.push(format!("{name}: expected a form like (math \"source\" \"expected\"), got {form}"));
            continue;
        };
        let items = list.copy_to_vec();
        let kind = match items.first() {
            Some(Value::Symbol(kind)) => kind.to_string(),
            _ => String::new(),
        };
        let texts: Option<Vec<String>> = items.iter().skip(1).map(read_text).collect();
        let Some(texts) = texts else {
            failures.push(format!("{name}: the arguments of {form} must be texts"));
            continue;
        };
        let (actual, expected) = match (kind.as_str(), texts.as_slice()) {
            ("group", [title]) => {
                group = title.clone();
                machine = start_machine();
                continue;
            }
            ("math", [source]) => (run_math_text(&mut machine, source), None),
            ("math", [source, expected]) => (run_math_text(&mut machine, source), Some(expected)),
            ("lisp", [source]) => (run_lisp_text(&mut machine, source), None),
            ("lisp", [source, expected]) => (run_lisp_text(&mut Machine::default(), source), Some(expected)),
            ("lisp-here", [source, expected]) => (run_lisp_text(&mut machine, source), Some(expected)),
            ("math-contains", [source, part]) => (run_math_text(&mut machine, source), Some(part)),
            ("lisp-contains", [source, part]) => (run_lisp_text(&mut Machine::default(), source), Some(part)),
            ("latex", [source, expected]) => (run_latex_text(&mut machine, source), Some(expected)),
            _ => {
                failures.push(format!("{name}: unknown form {form}"));
                continue;
            }
        };
        if let Some(expected) = expected {
            let passes = if kind.ends_with("-contains") { actual.contains(expected.as_str()) } else { &actual == expected };
            if !passes {
                failures.push(format!(
                    "{name} / {group}\n  source:   {}\n  expected: {expected}\n  actual:   {actual}",
                    texts[0]
                ));
            }
        }
    }
    failures
}

fn start_math_machine() -> Machine {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    let library = Path::new(env!("CARGO_MANIFEST_DIR")).join("../lib/math.lisp");
    machine.run_file(&library).unwrap();
    machine
}

fn assert_case_folder(folder: &str, start_machine: fn() -> Machine) {
    let files = list_case_files(folder);
    assert!(!files.is_empty(), "no case files in tests/{folder}");
    let workers: Vec<_> = files
        .into_iter()
        .map(|path| std::thread::spawn(move || run_case_file(&path, start_machine)))
        .collect();
    let failures: Vec<String> =
        workers.into_iter().flat_map(|worker| worker.join().expect("a case file panicked")).collect();
    assert!(failures.is_empty(), "{} failing case(s):\n{}", failures.len(), failures.join("\n"));
}

#[test]
fn passes_the_math_cases() {
    assert_case_folder("math", start_math_machine);
}

#[test]
fn passes_the_vm_cases() {
    assert_case_folder("vm", Machine::default);
}
