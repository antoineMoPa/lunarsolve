//! Runs the lisp library in /lib on what needs the host: files and notebook cells.
//! The math cases themselves live in tests/math/*.lisp.

use std::path::Path;

use lunarsolve::error::Error;
use lunarsolve::machine::Machine;
use lunarsolve::session::Session;
use lunarsolve::value::Value;

#[test]
fn runs_the_tour() {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    machine.run_file(Path::new("../lib/math.lisp")).unwrap();
    let tour = std::fs::read_to_string("../examples/tour.math").unwrap();
    let call = vec![Value::Symbol("run-file".into()), Value::build_text(&tour)];
    let result = match machine.run_expressions(&[Value::List(call.into())]) {
        Ok(value) => value.format_for_reading(),
        Err(Error::Run(message)) => message,
        Err(error) => error.to_string(),
    };
    assert_eq!(result, "nothing");
}

#[test]
fn splits_files_into_cells() {
    let mut session = Session::load_library().unwrap();
    let program = "a = 1\nb = 2\n\n\nfunction f(n)\n  n\n\n  return n\nend\n\nf(1)\n";
    let cells = session.split_into_cells(program);
    assert_eq!(
        cells,
        [
            "a = 1\nb = 2",
            "function f(n)\n  n\n\n  return n\nend",
            "f(1)"
        ]
    );
}
