mod notebook;
mod prompt;
mod web;

use std::path::Path;
use std::process::ExitCode;

use lunarsolve::bytecode::format_bytecode;
use lunarsolve::error::Error;
use lunarsolve::machine::Machine;
use lunarsolve::reader::read_program;
use lunarsolve::session::Session;
use lunarsolve::value::Value;

use notebook::{parse_save_request, Notebook};
use prompt::{run_prompt, Interpreter};
use web::{run_web_server, USUAL_PORT};

const USAGE: &str = "usage:
  lunarsolve                        start the math prompt
  lunarsolve file.math              run a math program
  lunarsolve --web                  open the notebook in a browser, with plots
  lunarsolve --web --port 8000      the same, on another port than 31416
  lunarsolve --lisp [file.lisp]     the same for our lisp
  lunarsolve --bytecode file.lisp   show the compiled code";

fn main() -> ExitCode {
    lunarsolve::prepare_engine();
    let arguments: Vec<String> = std::env::args().skip(1).collect();
    let arguments: Vec<&str> = arguments.iter().map(String::as_str).collect();
    let result = match arguments[..] {
        [] => run_math_prompt(),
        ["--web"] => run_web_server(USUAL_PORT),
        ["--web", "--port", port] => parse_port(port).and_then(run_web_server),
        ["--lisp"] => run_prompt(
            "lisp> ",
            ".lunarsolve_lisp_history",
            LispInterpreter::default(),
        )
        .map_err(|error| error.to_string()),
        ["--lisp", path] => Machine::default()
            .run_file(Path::new(path))
            .map(|_| ())
            .map_err(|error| error.to_string()),
        ["--bytecode", path] => print_bytecode(path).map_err(|error| error.to_string()),
        [path] if !path.starts_with('-') => run_math_file(path),
        _ => Err(USAGE.to_string()),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("{message}");
            ExitCode::FAILURE
        }
    }
}

fn parse_port(text: &str) -> Result<u16, String> {
    text.parse().map_err(|_| format!("{text} is not a port: choose a number up to 65535"))
}

fn print_bytecode(path: &str) -> Result<(), Error> {
    print!(
        "{}",
        format_bytecode(&Machine::default().compile_file(Path::new(path))?)
    );
    Ok(())
}

fn run_math_file(path: &str) -> Result<(), String> {
    let source = std::fs::read_to_string(path).map_err(|error| format!("{path}: {error}"))?;
    let result = Session::load_library()?.call_with_text("run-file", &source);
    result.map(|_| ()).map_err(|error| error.explain())
}

fn run_math_prompt() -> Result<(), String> {
    let interpreter = MathInterpreter {
        session: Session::load_library()?,
        notebook: Notebook::default(),
    };
    println!("Lunarsolve. Type help for examples, Ctrl-D to quit.");
    run_prompt("math> ", ".lunarsolve_history", interpreter).map_err(|error| error.to_string())
}

struct MathInterpreter {
    session: Session,
    notebook: Notebook,
}

impl Interpreter for MathInterpreter {
    fn needs_more_lines(&mut self, source: &str) -> bool {
        self.session.needs_more_lines(source)
    }

    fn run_source(&mut self, source: &str) -> Option<String> {
        if let Some(request) = parse_save_request(source) {
            let result = request.and_then(|path| self.notebook.save_to_file(path));
            return Some(result.unwrap_or_else(|message| message));
        }
        let result = self.session.call_with_text("run-math", source);
        let result = result
            .map_err(|error| error.explain())
            .map(|value| match value {
                Value::Nothing => None,
                value => Some(value.format_for_reading()),
            });
        if source.trim() != "help" {
            self.notebook.record_cell(source, &result);
        }
        result.unwrap_or_else(Some)
    }
}

#[derive(Default)]
struct LispInterpreter {
    machine: Machine,
}

impl Interpreter for LispInterpreter {
    fn needs_more_lines(&mut self, source: &str) -> bool {
        read_program(source) == Err(Error::UnfinishedSource)
    }

    fn run_source(&mut self, source: &str) -> Option<String> {
        match self.machine.run_source(source) {
            Ok(Value::Nothing) => None,
            Ok(value) => Some(value.to_string()),
            Err(error) => Some(error.to_string()),
        }
    }
}
