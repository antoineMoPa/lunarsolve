//! A plot that a program asked for, ready to be sampled for any visible ranges.

use std::rc::Rc;

use lunarsolve_kernels::numeric::NumericFunction;
use crate::plotting::contour::trace_contour;
use crate::plotting::curve::sample_curve;
use crate::plotting::fit::fit_equation;
use crate::plotting::glsl::compile_glsl_expression;
use crate::plotting::surface::{build_height_surface, build_implicit_surface, Mesh};
use crate::plotting::{choose_value_range, Range};
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum PlotKind {
    /// y = f(x)
    Curves,
    /// f(x, y) = 0
    Contours,
    /// z = f(x, y)
    Heights,
    /// f(x, y, z) = 0
    Surfaces,
    /// Domain coloring of a complex formula, drawn by the graphics card.
    Complex,
    /// Escape time of a complex formula, drawn by the graphics card.
    Fractal,
}

/// What the page needs to draw a complex plot on the graphics card.
pub struct GpuFormula {
    /// A GLSL vec2 expression of the variables v0 (z) and v1 (c).
    pub glsl: String,
    pub iterations: u32,
    /// A Julia set starts with the pixel as z, a Mandelbrot set with the pixel as c.
    pub is_julia: bool,
}

/// One formula or equation of a plot.
pub struct PlotItem {
    pub text: String,
    pub latex: String,
    function: NumericFunction,
    pub gpu: Option<GpuFormula>,
}

pub struct Plot {
    pub kind: PlotKind,
    /// The last name of curves and heights stands for the value of the formula.
    pub axis_names: Vec<Rc<str>>,
    pub ranges: Vec<Range>,
    /// The values of `t` that an animated plot loops over. None for a still plot.
    pub time: Option<Range>,
    pub items: Vec<PlotItem>,
}

/// How many values of `t` decide the ranges that an animated plot starts with.
const TIME_FIT_STEPS: usize = 12;

/// What to draw for one item.
pub enum Shape {
    /// Connected points. A NaN lifts the pen.
    Line(Vec<[f64; 2]>),
    /// Each pair of points is one segment.
    Segments(Vec<[f64; 2]>),
    Mesh(Mesh),
}

const CURVE_STEPS: usize = 1200;
const CONTOUR_STEPS: usize = 240;
const SURFACE_STEPS: usize = 72;
const HEIGHT_STEPS: usize = 140;

impl Plot {
    /// Reads what `plot` builds in plots.lisp:
    /// (plot kind (axis names...) ((start end)...) ((text latex formula)...) time)
    /// where time is () for a still plot, or (start end) for the values of t. The older form
    /// without time is a still plot.
    pub fn read_value(value: &Value) -> Result<Plot, String> {
        let invalid = || "the library built an invalid plot".to_string();
        let parts = read_list(value).ok_or_else(invalid)?;
        let (kind, names, ranges, items, time) = match &parts[..] {
            [_, kind, names, ranges, items] => (kind, names, ranges, items, None),
            [_, kind, names, ranges, items, time] => (kind, names, ranges, items, Some(time)),
            _ => return Err(invalid()),
        };
        let time = match time {
            Some(time) => match &read_list(time).ok_or_else(invalid)?[..] {
                [] => None,
                _ => Some(read_range(time).ok_or_else(invalid)?),
            },
            None => None,
        };
        let kind = match kind.to_string().as_str() {
            "curves" => PlotKind::Curves,
            "contours" => PlotKind::Contours,
            "heights" => PlotKind::Heights,
            "surfaces" => PlotKind::Surfaces,
            "complex" => PlotKind::Complex,
            "fractal" => PlotKind::Fractal,
            _ => return Err(invalid()),
        };
        let axis_names: Vec<Rc<str>> = read_list(names)
            .ok_or_else(invalid)?
            .iter()
            .map(|name| name.to_string().into())
            .collect();
        let input_count = match kind {
            PlotKind::Curves => 1,
            PlotKind::Contours | PlotKind::Heights => 2,
            PlotKind::Surfaces => 3,
            PlotKind::Complex | PlotKind::Fractal => axis_names.len(),
        };
        let input_names = axis_names.get(..input_count).ok_or_else(invalid)?;
        let mut plot_items = Vec::new();
        for item in read_list(items).ok_or_else(invalid)? {
            let item = read_list(&item).ok_or_else(invalid)?;
            if matches!(kind, PlotKind::Complex | PlotKind::Fractal) {
                plot_items.push(read_gpu_item(&item, input_names).ok_or_else(invalid)??);
                continue;
            }
            let [text, latex, formula] = &item[..] else {
                return Err(invalid());
            };
            plot_items.push(PlotItem {
                text: text.format_for_reading(),
                latex: latex.format_for_reading(),
                function: NumericFunction::compile_formula(formula, input_names)?,
                gpu: None,
            });
        }
        let given_ranges: Vec<Range> = read_list(ranges)
            .ok_or_else(invalid)?
            .iter()
            .map(|range| read_range(range).ok_or_else(invalid))
            .collect::<Result<_, _>>()?;
        let mut plot = Plot {
            kind,
            axis_names,
            ranges: given_ranges,
            time,
            items: plot_items,
        };
        if matches!(kind, PlotKind::Complex | PlotKind::Fractal) {
            return Ok(plot);
        }
        if plot.ranges.is_empty() {
            plot.ranges = plot.choose_input_ranges();
        }
        plot.add_value_range();
        Ok(plot)
    }

    fn choose_input_ranges(&mut self) -> Vec<Range> {
        match self.kind {
            PlotKind::Curves => vec![Range {
                start: -10.0,
                end: 10.0,
            }],
            PlotKind::Heights => vec![
                Range {
                    start: -5.0,
                    end: 5.0
                };
                2
            ],
            PlotKind::Contours => self.fit_every_item::<2>(),
            PlotKind::Surfaces => self.fit_every_item::<3>(),
            PlotKind::Complex | PlotKind::Fractal => Vec::new(),
        }
    }

    /// Ranges large enough for the shape of each item.
    fn fit_every_item<const AXES: usize>(&mut self) -> Vec<Range> {
        let times = list_fitting_times(self.time);
        let fitted: Vec<[Range; AXES]> = self
            .items
            .iter_mut()
            .flat_map(|item| {
                times.iter().map(|&time| {
                    item.function.set_time(time);
                    fit_equation(&mut item.function)
                })
                .collect::<Vec<_>>()
            })
            .collect();
        (0..AXES)
            .map(|axis| Range {
                start: fitted
                    .iter()
                    .map(|ranges| ranges[axis].start)
                    .fold(f64::MAX, f64::min),
                end: fitted
                    .iter()
                    .map(|ranges| ranges[axis].end)
                    .fold(f64::MIN, f64::max),
            })
            .collect()
    }

    /// Curves and heights also need a range for their values.
    fn add_value_range(&mut self) {
        let mut shown: Vec<Range> = Vec::new();
        let times = list_fitting_times(self.time);
        for item in &mut self.items {
            for &time in &times {
                item.function.set_time(time);
                match (self.kind, &self.ranges[..]) {
                    (PlotKind::Curves, &[input]) => {
                        let points = sample_curve(&mut item.function, input, CURVE_STEPS);
                        shown.push(choose_value_range(points.iter().map(|point| point[1])));
                    }
                    (PlotKind::Heights, &[x, y]) => {
                        shown.push(build_height_surface(&mut item.function, [x, y], 40).1);
                    }
                    _ => return,
                }
            }
        }
        self.ranges.push(Range {
            start: shown
                .iter()
                .map(|range| range.start)
                .fold(f64::MAX, f64::min),
            end: shown.iter().map(|range| range.end).fold(f64::MIN, f64::max),
        });
    }

    /// Samples one item over the visible ranges. Returns None for an unknown item, or when the
    /// ranges do not fit the kind of plot.
    /// An animated plot is sampled at `time`, which a still plot ignores.
    pub fn sample_item(&mut self, index: usize, ranges: &[Range], time: f64) -> Option<Shape> {
        let function = &mut self.items.get_mut(index)?.function;
        function.set_time(time);
        Some(match (self.kind, ranges) {
            (PlotKind::Curves, &[x, ..]) => Shape::Line(sample_curve(function, x, CURVE_STEPS)),
            (PlotKind::Contours, &[x, y]) => {
                Shape::Segments(trace_contour(function, [x, y], CONTOUR_STEPS))
            }
            (PlotKind::Heights, &[x, y, ..]) => {
                Shape::Mesh(build_height_surface(function, [x, y], HEIGHT_STEPS).0)
            }
            (PlotKind::Surfaces, &[x, y, z]) => {
                // Two more cells on each side, which the page cuts off at the box.
                let margin = 2.0 / SURFACE_STEPS as f64;
                let wider = [x, y, z].map(|range| range.add_margin(margin));
                Shape::Mesh(build_implicit_surface(function, wider, SURFACE_STEPS + 4))
            }
            _ => return None,
        })
    }
}

/// The values of `t` to measure, so that the first view holds the whole animation.
fn list_fitting_times(time: Option<Range>) -> Vec<f64> {
    match time {
        Some(range) => (0..=TIME_FIT_STEPS)
            .map(|step| range.locate_step(step, TIME_FIT_STEPS))
            .collect(),
        None => vec![0.0],
    }
}

fn read_list(value: &Value) -> Option<Vec<Value>> {
    match value {
        Value::List(items) => Some(items.copy_to_vec()),
        _ => None,
    }
}

fn read_range(value: &Value) -> Option<Range> {
    match &read_list(value)?[..] {
        [Value::Number(start), Value::Number(end)] => Some(Range {
            start: start.to_float(),
            end: end.to_float(),
        }),
        _ => None,
    }
}

/// Reads (text latex formula) or, for a fractal, (text latex formula iterations).
fn read_gpu_item(item: &[Value], names: &[Rc<str>]) -> Option<Result<PlotItem, String>> {
    let (text, latex, formula, iterations) = match item {
        [text, latex, formula] => (text, latex, formula, None),
        [text, latex, formula, Value::Number(iterations)] => {
            (text, latex, formula, iterations.to_small_integer())
        }
        _ => return None,
    };
    let glsl = match compile_glsl_expression(formula, names) {
        Ok(glsl) => glsl,
        Err(message) => return Some(Err(message)),
    };
    let nothing = Value::Number(Rational::from_count(0));
    Some(Ok(PlotItem {
        text: text.format_for_reading(),
        latex: latex.format_for_reading(),
        function: NumericFunction::compile_formula(&nothing, &[]).ok()?,
        gpu: Some(GpuFormula {
            glsl,
            iterations: iterations.unwrap_or(0).clamp(0, 5000) as u32,
            is_julia: names.len() == 1,
        }),
    }))
}
