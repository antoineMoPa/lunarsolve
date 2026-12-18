//! approx: numeric parts of a value become decimals.

use std::path::Path;

use lunarsolve::error::Error;
use lunarsolve::machine::Machine;
use lunarsolve::session::{Output, Session};
use lunarsolve::value::Value;

fn run_math_cases(cases: &[(&str, &str)]) {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    machine.run_file(Path::new("../lib/math.lisp")).unwrap();
    let mut run = |function: &str, text: &str| {
        let call = vec![Value::Symbol(function.into()), Value::build_text(text)];
        match machine.run_expressions(&[Value::List(call.into())]) {
            Ok(value) => value.format_for_reading(),
            Err(Error::Run(message)) => message,
            Err(error) => error.to_string(),
        }
    };
    run("run-math", "unknown x");
    for (text, expected) in cases {
        assert_eq!(run("run-math", text), *expected, "math: {text}");
    }
}

#[test]
fn approximates_numbers_and_constants() {
    run_math_cases(&[
        ("approx(sqrt(2))", "1.414213562"),
        ("approx(1/3)", "0.3333333333"),
        ("approx(sqrt(2), 4)", "1.414"),
        ("approx(pi)", "3.141592654"),
        ("approx(exp(1), 5)", "2.7183"),
        ("approx(5)", "5"),
        ("approx(1/8)", "0.125"),
        ("approx(-sqrt(2))", "-1.414213562"),
        ("approx(sigmoid(1))", "0.7310585786"),
        ("approx(1000000/7)", "142857.1429"),
        ("approx(1/700000)", "0.000001428571429"),
    ]);
}

#[test]
fn approximates_with_many_digits() {
    run_math_cases(&[
        ("approx(pi, 30)", "3.14159265358979323846264338328"),
        ("approx(sqrt(2), 30)", "1.41421356237309504880168872421"),
        ("approx(1/3, 25)", "0.3333333333333333333333333"),
    ]);
}

#[test]
fn approximates_complex_numbers() {
    run_math_cases(&[
        ("approx(exp(i*pi/3))", "0.5 + 0.8660254038*i"),
        ("approx(sqrt(2) + i)", "1.414213562 + i"),
        ("approx(sqrt(2)*i)", "1.414213562*i"),
        ("approx(1/3 - i/7)", "0.3333333333 - 0.1428571429*i"),
    ]);
}

#[test]
fn approximates_only_the_numeric_parts() {
    run_math_cases(&[
        ("approx(sqrt(2)*x)", "1.414213562*x"),
        ("approx(sqrt(2)*x + 1/3)", "1.414213562*x + 0.3333333333"),
        ("approx(x/3)", "0.3333333333*x"),
        ("approx(x^2 + sqrt(3))", "x^2 + 1.732050808"),
        ("approx(sin(x) + sqrt(2))", "sin(x) + 1.414213562"),
    ]);
}

#[test]
fn approximates_lists_item_by_item() {
    run_math_cases(&[
        ("approx([1/3, sqrt(2), 4])", "[0.3333333333, 1.414213562, 4]"),
        ("approx([[1/2, 1/3], [2, sqrt(2)]], 3)", "[[0.5, 0.333], [2, 1.41]]"),
        ("approx(fft([1, 2, 3]))", "[6, -1.5 + 0.866025404*i, -1.5 - 0.866025404*i]"),
    ]);
}

#[test]
fn computes_with_approximate_numbers() {
    run_math_cases(&[
        ("approx(sqrt(2)) * 2", "2.828427124"),
        ("approx(1/3) + 1", "1.333333333"),
        ("approx(1/2) == 1/2", "true"),
        ("0.5 * 4", "2"),
        ("1/3 + 1/6", "1/2"),
    ]);
}

#[test]
fn rejects_wrong_digits() {
    run_math_cases(&[
        ("approx(pi, 0)", "approx expects a number of digits from 1 to 100, got 0"),
        ("approx(pi, 1/2)", "approx expects a number of digits from 1 to 100, got 1/2"),
    ]);
}

#[test]
fn prints_approximate_numbers_in_latex() {
    for (source, expected) in [
        ("approx(sqrt(2)*x)", r"1.414213562 \, x"),
        ("approx(sqrt(2))", "1.414213562"),
        ("approx(-1/3)", "-0.3333333333"),
    ] {
        let mut session = Session::load_library().unwrap();
        let result = session.run_cell(&format!("unknown x\n{source}"));
        match result.outputs.last() {
            Some(Output::Formula { latex, .. }) => assert_eq!(latex, expected, "{source}"),
            _ => panic!("{source} shows no formula"),
        }
    }
}
