//! Activation functions: exact values, lists, derivatives and plots.

use std::path::Path;

use lunarsolve::error::Error;
use lunarsolve::machine::Machine;
use lunarsolve::plot::Shape;
use lunarsolve::session::{Output, Session};
use lunarsolve::value::Value;

fn run_math_text(machine: &mut Machine, text: &str) -> String {
    let call = vec![Value::Symbol("run-math".into()), Value::build_text(text)];
    match machine.run_expressions(&[Value::List(call.into())]) {
        Ok(value) => value.format_for_reading(),
        Err(Error::Run(message)) => message,
        Err(error) => error.to_string(),
    }
}

fn assert_results(cases: &[(&str, &str)]) {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    machine.run_file(Path::new("../lib/math.lisp")).unwrap();
    run_math_text(&mut machine, "unknown x, a");
    for (text, expected) in cases {
        assert_eq!(run_math_text(&mut machine, text), *expected, "math: {text}");
    }
}

#[test]
fn computes_exact_activations() {
    assert_results(&[
        ("relu(-3)", "0"),
        ("relu(5/2)", "5/2"),
        ("leaky_relu(-2)", "-1/50"),
        ("leaky_relu(-2, 1/2)", "-1"),
        ("leaky_relu(3)", "3"),
        ("elu(2)", "2"),
        ("sigmoid(0)", "1/2"),
        ("tanh(0)", "0"),
        ("softplus(0)", "ln(2)"),
        ("gelu(0)", "0"),
        ("silu(0)", "0"),
        ("swish(0)", "0"),
        ("erf(0)", "0"),
        ("step(-1)", "0"),
        ("step(0)", "1"),
    ]);
}

#[test]
fn keeps_activations_of_unknowns_symbolic() {
    assert_results(&[
        ("sigmoid(x)", "sigmoid(x)"),
        ("swish(x)", "silu(x)"),
        ("leaky_relu(x)", "leaky_relu(x, 1/100)"),
        ("relu(x) + relu(x)", "2*relu(x)"),
        ("replace(sigmoid(x), x, 0)", "1/2"),
        ("relu(sigmoid(x))", "relu(sigmoid(x))"),
    ]);
}

#[test]
fn applies_activations_item_by_item() {
    assert_results(&[
        ("relu([1, -2, [3, -4]])", "[1, 0, [3, 0]]"),
        ("sigmoid([0, x])", "[1/2, sigmoid(x)]"),
        ("softmax([0, 0])", "[1/2, 1/2]"),
        ("softmax([0, 0, 0, 0])", "[1/4, 1/4, 1/4, 1/4]"),
        ("softmax([[0, 0], [1, 1]])", "[[1/2, 1/2], [1/2, 1/2]]"),
        ("softmax([])", "softmax expects a list with items"),
        ("relu(sigmoid)", "cannot calculate with <function sigmoid>"),
    ]);
}

#[test]
fn derives_activations() {
    assert_results(&[
        ("derive(sigmoid(x))", "(-sigmoid(x) + 1)*sigmoid(x)"),
        ("derive(tanh(x))", "-tanh(x)^2 + 1"),
        ("derive(relu(x))", "step(x)"),
        ("derive(softplus(x))", "sigmoid(x)"),
        ("derive(erf(x))", "2*exp(-x^2)/sqrt(pi)"),
        ("derive(tanh(x^2))", "2*x*(-tanh(x^2)^2 + 1)"),
        ("derive(silu(x))", "x*(-sigmoid(x) + 1)*sigmoid(x) + sigmoid(x)"),
        ("derive(leaky_relu(2*x))", "99*step(2*x)/50 + 1/50"),
        ("derive(gelu(x))", "sqrt(2)*x*exp(-x^2/2)/(2*sqrt(pi)) + erf(sqrt(2)*x/2)/2 + 1/2"),
    ]);
}

fn sample_lines(source: &str) -> Vec<Vec<[f64; 2]>> {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(&format!("unknown x\n{source}"));
    assert_eq!(result.error.map(|error| error.message), None, "{source}");
    let Some(Output::Plot(mut plot)) = result.outputs.into_iter().next() else {
        panic!("{source} shows no plot");
    };
    let ranges = plot.ranges.clone();
    (0..plot.items.len())
        .map(|index| match plot.sample_item(index, &ranges, 0.0).unwrap() {
            Shape::Line(points) | Shape::Segments(points) => points,
            Shape::Mesh(_) => panic!("{source} is a mesh"),
        })
        .collect()
}

fn find_value_near(points: &[[f64; 2]], x: f64) -> f64 {
    points
        .iter()
        .min_by(|a, b| (a[0] - x).abs().total_cmp(&(b[0] - x).abs()))
        .unwrap()[1]
}

#[test]
fn plots_activations() {
    let lines = sample_lines("plot([relu(x), gelu(x), sigmoid(x), tanh(x), erf(x)], -4, 4)");
    let [relu, gelu, sigmoid, tanh, erf] = &lines[..] else {
        panic!("expected 5 curves, got {}", lines.len());
    };
    assert!((find_value_near(relu, 3.0) - 3.0).abs() < 0.05);
    assert_eq!(find_value_near(relu, -3.0), 0.0);
    assert!((find_value_near(gelu, 3.0) - 2.9960).abs() < 0.05);
    assert!(find_value_near(gelu, -4.0).abs() < 1e-3);
    assert!((find_value_near(sigmoid, 0.0) - 0.5).abs() < 0.05);
    assert!(find_value_near(sigmoid, 4.0) > 0.98);
    assert!((find_value_near(tanh, -4.0) + 0.9993).abs() < 1e-3);
    assert!((find_value_near(erf, 1.0) - 0.8427).abs() < 0.05);
}

#[test]
fn plots_activations_with_two_arguments() {
    let lines = sample_lines("plot([leaky_relu(x), elu(x), softplus(x), silu(x), step(x)], -4, 4)");
    assert_eq!(lines.len(), 5);
    assert!((find_value_near(&lines[0], -4.0) + 0.04).abs() < 0.01);
    assert!((find_value_near(&lines[1], -4.0) + 0.98).abs() < 0.02);
}
