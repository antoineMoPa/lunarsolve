//! Activation functions: plotted curves. Exact values live in tests/math/activations.lisp.

use lunarsolve::plot::Shape;
use lunarsolve::session::{Output, Session};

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
