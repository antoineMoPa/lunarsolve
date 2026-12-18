//! Vectors and matrices: operators, determinants, inverses and LaTeX.

use std::path::Path;

use lunarsolve::error::Error;
use lunarsolve::machine::Machine;
use lunarsolve::session::{Output, Session};
use lunarsolve::value::Value;

fn load_math_library() -> Machine {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    machine.run_file(Path::new("../lib/math.lisp")).unwrap();
    machine
}

fn call_with_text(machine: &mut Machine, function: &str, text: &str) -> String {
    let call = vec![Value::Symbol(function.into()), Value::build_text(text)];
    match machine.run_expressions(&[Value::List(call.into())]) {
        Ok(value) => value.format_for_reading(),
        Err(Error::Run(message)) => message,
        Err(error) => error.to_string(),
    }
}

fn assert_results(cases: &[(&str, &str)]) {
    let mut machine = load_math_library();
    call_with_text(&mut machine, "run-math", "unknown x, y, a, b, c, d");
    for (text, expected) in cases {
        let result = call_with_text(&mut machine, "run-math", text);
        assert_eq!(result, *expected, "math: {text:.200}");
    }
}

#[test]
fn does_vector_arithmetic() {
    assert_results(&[
        ("[1, 2, 3] + [4, 5, 6]", "[5, 7, 9]"),
        ("[1, 2, 3] - [1, 1, 1]", "[0, 1, 2]"),
        ("2 * [1, 2, 3]", "[2, 4, 6]"),
        ("[1, 2] * x", "[x, 2*x]"),
        ("[2, 4] / 2", "[1, 2]"),
        ("dot([1, 2, 3], [4, 5, 6])", "32"),
        ("dot([a, b], [c, d])", "a*c + b*d"),
        ("cross([1, 0, 0], [0, 1, 0])", "[0, 0, 1]"),
        ("norm([3, 4])", "5"),
        ("norm([1, 1])", "sqrt(2)"),
        ("[1, 2] + [1, 2, 3]", "cannot add a vector of 2 and a vector of 3"),
        ("[1, 2] * [3, 4]", "cannot multiply two vectors, use dot(u, v)"),
    ]);
}

#[test]
fn does_matrix_arithmetic() {
    assert_results(&[
        ("[[1, 2], [3, 4]] + [[1, 1], [1, 1]]", "[[2, 3], [4, 5]]"),
        ("[[1, 2], [3, 4]] * [[0, 1], [1, 0]]", "[[2, 1], [4, 3]]"),
        ("[[1, 2], [3, 4]] * [1, 1]", "[3, 7]"),
        ("[1, 1] * [[1, 2], [3, 4]]", "[4, 6]"),
        ("matmul([[1, 2], [3, 4]], [[1, 0], [0, 1]])", "[[1, 2], [3, 4]]"),
        ("3 * [[1, 2], [3, 4]]", "[[3, 6], [9, 12]]"),
        ("[[1, 2], [3, 4]]^2", "[[7, 10], [15, 22]]"),
        ("[[1, 2], [3, 4]]^0", "[[1, 0], [0, 1]]"),
        ("[[1, 2], [3, 4]]^-1", "[[-2, 1], [3/2, -1/2]]"),
        ("[[1, 1], [1, 0]]^10", "[[89, 55], [55, 34]]"),
        ("[[1, 2, 3], [4, 5, 6]] * [[1, 2], [3, 4]]",
         "cannot multiply a 2x3 matrix by a 2x2 matrix"),
        ("[[1, 2], [3, 4]][2][1]", "3"),
        ("transpose([[1, 2, 3], [4, 5, 6]])", "[[1, 4], [2, 5], [3, 6]]"),
        ("identity(2)", "[[1, 0], [0, 1]]"),
        ("zeros(2, 3)", "[[0, 0, 0], [0, 0, 0]]"),
        ("size([[1, 2, 3], [4, 5, 6]])", "[2, 3]"),
        ("trace([[1, 2], [3, 4]])", "5"),
        ("m = [[1, 2], [3, 4]]\nm * m == m^2", "true"),
    ]);
}

#[test]
fn computes_determinants_and_inverses() {
    assert_results(&[
        ("det([[1, 2], [3, 4]])", "-2"),
        ("det([[2, 0, 0], [0, 3, 0], [0, 0, 4]])", "24"),
        ("det([[1, 2, 3], [4, 5, 6], [7, 8, 10]])", "-3"),
        ("det([[1, 2], [2, 4]])", "0"),
        ("det([[a, b], [c, d]])", "a*d - b*c"),
        ("inverse([[a, b], [c, d]])", "[[d/(a*d - b*c), -b/(a*d - b*c)], [-c/(a*d - b*c), a/(a*d - b*c)]]"),
        ("inverse([[2, 0], [0, 4]])", "[[1/2, 0], [0, 1/4]]"),
        ("inverse([[1, 2], [2, 4]])", "the matrix has no inverse"),
        ("[[1, 2], [3, 4]] * inverse([[1, 2], [3, 4]])", "[[1, 0], [0, 1]]"),
        ("rank([[1, 2], [2, 4]])", "1"),
        ("rank([[1, 2, 3], [4, 5, 6], [7, 8, 9]])", "2"),
        ("rank(identity(3))", "3"),
        ("solve([[2, 1], [1, 3]], [3, 5])", "[4/5, 7/5]"),
        ("solve([[1, 2], [2, 4]], [1, 2])", "the system has no single solution"),
        ("det([[1, 2, 3], [4, 5, 6]])", "det expects a square matrix, got 2x3 matrix"),
    ]);
}

#[test]
fn shows_matrices_in_latex() {
    for (source, expected) in [
        ("[[1, 2], [x, 4]]", r"\begin{pmatrix}1 & 2 \\ x & 4\end{pmatrix}"),
        ("[1, 2]", r"\left[1,\; 2\right]"),
        ("[[1/2, 0], [0, x^2]]", r"\begin{pmatrix}\frac{1}{2} & 0 \\ 0 & x^{2}\end{pmatrix}"),
    ] {
        let mut session = Session::load_library().unwrap();
        let result = session.run_cell(&format!("unknown x\n{source}"));
        match result.outputs.last() {
            Some(Output::Formula { latex, .. }) => assert_eq!(latex, expected, "{source}"),
            _ => panic!("{source} shows no formula"),
        }
    }
}
