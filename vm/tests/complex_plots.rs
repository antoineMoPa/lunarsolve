//! Plots that the graphics card draws: domain coloring and fractals.

use lunarsolve::plot::{Plot, PlotKind};
use lunarsolve::session::{Output, Session};

fn run_plot(source: &str) -> Result<Plot, String> {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(&format!("unknown z, c, w, t\n{source}"));
    match (result.error, result.outputs.into_iter().next()) {
        (Some(error), _) => Err(error.message),
        (None, Some(Output::Plot(plot))) => Ok(plot),
        _ => panic!("{source} shows no plot"),
    }
}

fn read_glsl(plot: &Plot) -> (String, u32, bool) {
    let gpu = plot.items[0].gpu.as_ref().unwrap();
    (gpu.glsl.clone(), gpu.iterations, gpu.is_julia)
}

#[test]
fn plots_complex_formulas() {
    let plot = run_plot("plot_complex(z^3 - 1)").unwrap();
    assert_eq!(plot.kind, PlotKind::Complex);
    assert_eq!(plot.axis_names.join(" "), "z");
    assert_eq!(read_glsl(&plot).0, "(cpower_integer(v0, 3) + vec2(-1.0, 0.0))");
    let plot = run_plot("plot_complex(exp(i*w) - 1/w, -3, 3)").unwrap();
    assert_eq!(plot.axis_names.join(" "), "w");
    assert_eq!((plot.ranges[0].start, plot.ranges[1].end), (-3.0, 3.0));
    assert!(read_glsl(&plot).0.contains("ccosine(v0)"));
}

#[test]
fn draws_the_mandelbrot_and_julia_sets() {
    let mandelbrot = run_plot("fractal(z^2 + c)").unwrap();
    assert_eq!(mandelbrot.kind, PlotKind::Fractal);
    assert_eq!(mandelbrot.axis_names.join(" "), "z c");
    assert_eq!(read_glsl(&mandelbrot), ("(csquare(v0) + v1)".to_string(), 200, false));
    let julia = run_plot("fractal(z^2 + (-4/5 + 39/250*i), 500)").unwrap();
    assert_eq!(julia.axis_names.join(" "), "z");
    let (glsl, iterations, is_julia) = read_glsl(&julia);
    assert_eq!((iterations, is_julia), (500, true));
    assert!(glsl.contains("csquare(v0)") && glsl.contains("vec2(-0.8, 0.0)") && glsl.contains("0.156"), "{glsl}");
}

#[test]
fn explains_what_it_cannot_draw() {
    for (source, expected) in [
        ("plot_complex(3)", "plot_complex needs a formula with one unknown, like plot_complex(z^2 - 1), and this has 0"),
        ("plot_complex(z + w)", "plot_complex needs a formula with one unknown, like plot_complex(z^2 - 1), and this has 2"),
        ("plot_complex(z, 1)", "write the range like plot_complex(z^2 - 1, -3, 3)"),
        ("fractal(w^2)", "fractal needs a formula of z, and maybe c, like fractal(z^2 + c)"),
        ("fractal(c^2)", "fractal needs a formula of z, and maybe c, like fractal(z^2 + c)"),
        ("fractal(z^2 + c, 0)", "the number of iterations is a whole number from 1 to 5000, like fractal(z^2 + c, 500)"),
        ("unknown g(z); plot_complex(g(z))", "cannot draw g: the graphics card only knows + * ^ sin cos exp ln abs atan"),
    ] {
        assert_eq!(run_plot(source).err().as_deref(), Some(expected), "{source}");
    }
}

#[test]
fn animates_complex_plots_with_t() {
    let julia = run_plot("fractal(z^2 + exp(i*t), 300)").unwrap();
    assert_eq!(julia.axis_names.join(" "), "z");
    let time = julia.time.unwrap();
    assert_eq!((time.start, time.end), (0.0, 6.283185307179586));
    let (glsl, iterations, is_julia) = read_glsl(&julia);
    assert_eq!((iterations, is_julia), (300, true));
    assert!(glsl.contains("uTime"), "{glsl}");
    let mandelbrot = run_plot("fractal(z^2 + c + t, t, 1, 2)").unwrap();
    assert_eq!(mandelbrot.axis_names.join(" "), "z c");
    assert_eq!(mandelbrot.time.map(|time| (time.start, time.end)), Some((1.0, 2.0)));
    assert_eq!(read_glsl(&mandelbrot).1, 200);
    let domain = run_plot("plot_complex(z^2 + t, -3, 3, t, 0, 1)").unwrap();
    assert_eq!(domain.axis_names.join(" "), "z");
    assert_eq!((domain.ranges[0].start, domain.ranges[0].end), (-3.0, 3.0));
    assert_eq!(domain.time.map(|time| (time.start, time.end)), Some((0.0, 1.0)));
    assert!(run_plot("fractal(z^2 + c)").unwrap().time.is_none());
    assert!(run_plot("fractal(z^2 + c, 100, t, 0, 1)").is_err());
}
