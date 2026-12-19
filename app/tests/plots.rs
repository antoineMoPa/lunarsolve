//! Checks plots from the program text down to the sampled points.

use lunarsolve::plot::{Plot, PlotKind, Shape};
use lunarsolve::plotting::surface::Mesh;
use lunarsolve::session::{Output, Session};

fn run_plot(source: &str) -> Result<Plot, String> {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(&format!("unknown x, y, z, a, b, t\n{source}"));
    match (result.error, result.outputs.into_iter().next()) {
        (Some(error), _) => Err(error.message),
        (None, Some(Output::Plot(plot))) => Ok(plot),
        _ => panic!("{source} shows no plot"),
    }
}

fn sample_first_item(plot: &mut Plot) -> Shape {
    let ranges = plot.ranges.clone();
    plot.sample_item(0, &ranges, 0.0).unwrap()
}

fn sample_line(source: &str) -> Vec<[f64; 2]> {
    match sample_first_item(&mut run_plot(source).unwrap()) {
        Shape::Line(points) | Shape::Segments(points) => points,
        _ => panic!("{source} is not a line"),
    }
}

fn sample_mesh(source: &str) -> Mesh {
    match sample_first_item(&mut run_plot(source).unwrap()) {
        Shape::Mesh(mesh) => mesh,
        _ => panic!("{source} is not a mesh"),
    }
}

fn count_pen_lifts(points: &[[f64; 2]]) -> usize {
    points
        .windows(2)
        .filter(|pair| pair[0][1].is_finite() && pair[1][1].is_nan())
        .count()
}

#[test]
fn chooses_the_kind_of_plot() {
    for (source, kind, axes) in [
        ("plot(sin(x))", PlotKind::Curves, "x y"),
        ("plot(3)", PlotKind::Curves, "x y"),
        ("plot(sin(pi*x) + e)", PlotKind::Curves, "x y"),
        ("plot([a, a^2])", PlotKind::Curves, "a x"),
        ("plot(x^2 + y^2 == 4)", PlotKind::Contours, "x y"),
        ("plot([x^2, x == 1])", PlotKind::Contours, "x y"),
        ("plot(x*y)", PlotKind::Heights, "x y z"),
        ("plot(x^2 + y^2 + z^2 == 4)", PlotKind::Surfaces, "x y z"),
    ] {
        let plot = run_plot(source).unwrap();
        assert_eq!(
            (plot.kind, plot.axis_names.join(" ").as_str()),
            (kind, axes),
            "{source}"
        );
    }
}

/// Sampling refuses a function without a numeric value, after the cell runs: the other errors are
/// in tests/math/plots.lisp.
#[test]
fn explains_what_it_cannot_plot() {
    assert_eq!(
        run_plot("unknown g(x); plot(g(x))").err().as_deref(),
        Some("cannot plot g: it has no numeric value")
    );
}

#[test]
fn reads_ranges() {
    let plot = run_plot("plot(x*y, y, 0, 1, x, -2, 1/2)").unwrap();
    let ranges: Vec<_> = plot
        .ranges
        .iter()
        .map(|range| (range.start, range.end))
        .collect();
    assert_eq!(ranges[..2], [(-2.0, 0.5), (0.0, 1.0)]);
    let fitted = run_plot("plot(x^2 + y^2 + z^2 == 4)").unwrap();
    assert!(fitted
        .ranges
        .iter()
        .all(|range| range.start < -2.0 && range.start > -3.5));
}

#[test]
fn samples_curves() {
    for [x, y] in sample_line("plot(sin(x)/2 + x^2)") {
        assert!((y - (x.sin() / 2.0 + x * x)).abs() < 1e-9);
    }
    assert_eq!(count_pen_lifts(&sample_line("plot(sin(x))")), 0);
    assert_eq!(count_pen_lifts(&sample_line("plot(exp(x))")), 0);
    assert_eq!(count_pen_lifts(&sample_line("plot(1/x, -3, 5)")), 1);
    assert_eq!(count_pen_lifts(&sample_line("plot(1/x^2, -3, 5)")), 1);
    assert_eq!(count_pen_lifts(&sample_line("plot(abs(x)/x, -3, 5)")), 1);
    assert_eq!(
        count_pen_lifts(&sample_line("plot(sin(x)/cos(x), -5, 5)")),
        4
    );
    // The square root starts exactly at 0.
    let root = sample_line("plot(sqrt(x), -1, 2)");
    let first = root.iter().find(|point| point[1].is_finite()).unwrap();
    assert!(first[0].abs() < 1e-9 && first[1].abs() < 1e-4, "{first:?}");
}

#[test]
fn traces_equations() {
    let circle = sample_line("plot(x^2 + y^2 == 4)");
    assert!(circle.len() > 200);
    let length: f64 = circle
        .chunks(2)
        .map(|pair| (pair[0][0] - pair[1][0]).hypot(pair[0][1] - pair[1][1]))
        .sum();
    assert!(
        (length - 4.0 * std::f64::consts::PI).abs() < 0.01,
        "{length}"
    );
    assert!(circle
        .iter()
        .all(|point| (point[0].hypot(point[1]) - 2.0).abs() < 1e-5));
    // y = 1/x has no point on the axes, where it jumps.
    let hyperbola = sample_line("plot(y == 1/x)");
    for [x, y] in hyperbola {
        assert!((x * y - 1.0).abs() < 1e-2, "{x} {y}");
    }
}

#[test]
fn builds_closed_surfaces() {
    // Edges minus faces plus vertices: 2 for a sphere, 0 for a torus.
    for (source, characteristic) in [
        ("plot(x^2 + y^2 + z^2 == 4)", 2),
        ("plot((sqrt(x^2 + y^2) - 2)^2 + z^2 == 1/2)", 0),
    ] {
        let mesh = sample_mesh(source);
        let mut edges = std::collections::HashMap::new();
        for [a, b, c] in &mesh.triangles {
            for (start, end) in [(a, b), (b, c), (c, a)] {
                *edges.entry((*start.min(end), *start.max(end))).or_insert(0) += 1;
            }
        }
        assert!(
            edges.values().all(|count| *count == 2),
            "{source} has holes"
        );
        let value = mesh.positions.len() as i64 - edges.len() as i64 + mesh.triangles.len() as i64;
        assert_eq!(value, characteristic, "{source}");
    }
}

#[test]
fn places_surfaces_exactly() {
    let mesh = sample_mesh("plot(x^2 + y^2 + z^2 == 4)");
    for (position, normal) in mesh.positions.iter().zip(&mesh.normals) {
        let length = position.iter().map(|part| part * part).sum::<f32>().sqrt();
        assert!((length - 2.0).abs() < 1e-4, "{position:?}");
        for axis in 0..3 {
            assert!((position[axis] / length - normal[axis]).abs() < 1e-3);
        }
    }
    // Triangles turn the same way as the normals.
    for [a, b, c] in &mesh.triangles {
        let [a, b, c] = [a, b, c].map(|index| mesh.positions[*index as usize]);
        let side = |p: [f32; 3], q: [f32; 3]| [p[0] - q[0], p[1] - q[1], p[2] - q[2]];
        let (u, v) = (side(b, a), side(c, a));
        let cross = [
            u[1] * v[2] - u[2] * v[1],
            u[2] * v[0] - u[0] * v[2],
            u[0] * v[1] - u[1] * v[0],
        ];
        let facing: f32 = cross
            .iter()
            .zip(a)
            .map(|(part, position)| part * position)
            .sum();
        assert!(facing > -1e-6);
    }
    // 1/(x - 1) jumps at x = 1, and a jump is not a surface.
    let jump = sample_mesh("plot(z == 1/(x - 1) + y, -3, 3)");
    for [x, y, z] in jump.positions {
        assert!((z - y - 1.0 / (x - 1.0)).abs() < 0.2, "{x} {y} {z}");
    }
}

#[test]
fn builds_heights() {
    let mesh = sample_mesh("plot(x*y)");
    assert!(mesh
        .positions
        .iter()
        .all(|[x, y, z]| (x * y - z).abs() < 1e-4));
    assert!(!mesh.triangles.is_empty());
}

#[test]
fn plots_several_formulas_given_as_arguments() {
    for (source, count, first_start) in [
        ("plot(gelu(x), relu(x))", 2, None),
        ("plot(gelu(x), relu(x), sigmoid(x), -4, 4)", 3, Some(-4.0)),
        ("plot([sin(x), cos(x)], x/3)", 3, None),
        ("plot(x^2 + y^2 == 4, y == x)", 2, None),
        ("plot(x*y, x, -5, 5, y, 0, 1)", 1, Some(-5.0)),
        ("plot(x*y, x - y, x, -5, 5, y, 0, 1)", 2, Some(-5.0)),
    ] {
        let plot = run_plot(source).unwrap();
        assert_eq!(plot.items.len(), count, "{source}");
        if let Some(start) = first_start {
            assert_eq!(plot.ranges[0].start, start, "{source}");
        }
    }
    assert_eq!(
        run_plot("plot(sin(x), cos(x), -4, 4)").unwrap().ranges[0].start,
        -4.0
    );
}

fn sample_line_at(plot: &mut Plot, time: f64) -> Vec<[f64; 2]> {
    let ranges = plot.ranges.clone();
    match plot.sample_item(0, &ranges, time).unwrap() {
        Shape::Line(points) | Shape::Segments(points) => points,
        _ => panic!("not a line"),
    }
}

#[test]
fn animates_plots_with_t() {
    for (source, kind, axes) in [
        ("plot(sin(2x + t))", PlotKind::Curves, "x y"),
        ("plot(x^2 + y^2 == 1 + sin(t)^2)", PlotKind::Contours, "x y"),
        ("plot(sin(x + t)*y)", PlotKind::Heights, "x y z"),
        ("plot(x^2 + y^2 + z^2 == 1 + t)", PlotKind::Surfaces, "x y z"),
    ] {
        let plot = run_plot(source).unwrap();
        assert_eq!((plot.kind, plot.axis_names.join(" ").as_str()), (kind, axes), "{source}");
        let time = plot.time.unwrap();
        assert_eq!((time.start, time.end), (0.0, 6.283185307179586), "{source}");
    }
    assert!(run_plot("plot(sin(x))").unwrap().time.is_none());
}

#[test]
fn reads_the_range_of_t() {
    for source in [
        "plot(sin(x + t), x, -5, 5, t, 1, 3)",
        "plot(sin(x + t), t, 1, 3, x, -5, 5)",
        "plot(sin(x + t), -5, 5, t, 1, 3)",
    ] {
        let plot = run_plot(source).unwrap();
        let time = plot.time.unwrap();
        assert_eq!((time.start, time.end), (1.0, 3.0), "{source}");
        assert_eq!((plot.ranges[0].start, plot.ranges[0].end), (-5.0, 5.0), "{source}");
    }
}

#[test]
fn samples_a_curve_at_each_time() {
    let mut plot = run_plot("plot(sin(x + t), -3, 3)").unwrap();
    let start = sample_line_at(&mut plot, 0.0);
    let later = sample_line_at(&mut plot, 1.0);
    assert_eq!(start.len(), later.len());
    for (before, after) in start.iter().zip(&later) {
        assert!((before[1] - before[0].sin()).abs() < 1e-12);
        assert!((after[1] - (after[0] + 1.0).sin()).abs() < 1e-12);
    }
}

#[test]
fn fits_the_ranges_to_the_whole_animation() {
    // The circle grows from radius 1 to 3: the first view must hold the largest.
    let plot = run_plot("plot(x^2 + y^2 == (1 + t)^2, t, 0, 2)").unwrap();
    assert!(plot.ranges[0].end >= 3.0, "{:?}", plot.ranges);
    let plot = run_plot("plot(10*sin(x) + t*50, -3, 3, t, 0, 1)").unwrap();
    assert!(plot.ranges[1].end >= 55.0, "{:?}", plot.ranges);
}

fn sample_values(source: &str) -> (Vec<usize>, Vec<f32>) {
    match sample_first_item(&mut run_plot(source).unwrap()) {
        Shape::Grid(grid) => (grid.sides, grid.values),
        _ => panic!("{source} is not a grid"),
    }
}

#[test]
fn chooses_the_kind_of_heat_map() {
    for (source, kind, axes) in [
        ("heatmap(x*y)", PlotKind::Heatmap, "x y"),
        ("heatmap(sin(a), -1, 1)", PlotKind::Heatmap, "a x"),
        ("heatmap(x*y*z)", PlotKind::Volume, "x y z"),
        ("heatmap(x, x^2 + y^2 + z^2 == 1)", PlotKind::Surfaces, "x y z"),
        ("unknown theta, phi; plot_spherical(cos(theta))", PlotKind::Spherical, "x y z"),
    ] {
        let plot = run_plot(source).unwrap();
        assert_eq!(plot.kind, kind, "{source}");
        assert_eq!(plot.axis_names.join(" "), axes, "{source}");
        assert!(plot.color_range.is_some(), "{source}");
    }
    assert!(run_plot("plot(x*y)").unwrap().color_range.is_none());
}

#[test]
fn samples_heat_maps_with_the_first_axis_fastest() {
    let (sides, values) = sample_values("heatmap(x + 10y, x, 0, 1, y, 0, 2)");
    assert_eq!(values.len(), sides[0] * sides[1]);
    assert_eq!((values[0], values[sides[0] - 1], values[values.len() - 1]), (0.0, 1.0, 21.0));
    let (sides, values) = sample_values("heatmap(x + 10y + 100z, 0, 1)");
    assert_eq!(values.len(), sides[0] * sides[1] * sides[2]);
    assert_eq!((values[sides[0] - 1], values[values.len() - 1]), (1.0, 111.0));
}

#[test]
fn colors_keep_small_peaks_but_not_spikes() {
    let peak = run_plot("heatmap(exp(-x^2 - y^2 - z^2))").unwrap().color_range.unwrap();
    assert!(peak.end > 0.9, "{peak:?}");
    let spike = run_plot("heatmap(1/(x^2 + y^2), -1, 1)").unwrap().color_range.unwrap();
    assert!(spike.end < 100.0, "{spike:?}");
    let moving = run_plot("heatmap(t*x, -1, 1, t, 0, 3)").unwrap().color_range.unwrap();
    assert_eq!((moving.start, moving.end), (-3.0, 3.0));
}

#[test]
fn colors_surfaces_by_value() {
    let mesh = sample_mesh("heatmap(x + y, x^2 + y^2 + z^2 == 1)");
    assert_eq!(mesh.values.len(), mesh.positions.len());
    assert!(mesh.positions.iter().zip(&mesh.values).all(|([x, y, _], value)| (x + y - value).abs() < 1e-5));
}

#[test]
fn places_spherical_plots_around_the_origin() {
    // cos(theta) is z/r, and the radius abs(cos(theta)) gives two balls of diameter 1.
    let mesh = sample_mesh("unknown theta; plot_spherical(cos(theta))");
    for ([x, y, z], value) in mesh.positions.iter().zip(&mesh.values) {
        assert!((x * x + y * y + z * z - z.abs()).abs() < 1e-5);
        assert!((value.signum() - z.signum()).abs() < 1e-5 || z.abs() < 1e-5);
    }
    // The normals of a ball point away from the origin.
    let ball = sample_mesh("unknown theta; plot_spherical(cos(theta), 1)");
    for (position, normal) in ball.positions.iter().zip(&ball.normals) {
        let along: f32 = position.iter().zip(normal).map(|(a, b)| a * b).sum();
        assert!(along > 0.999, "{position:?} {normal:?}");
    }
}
