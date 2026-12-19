//! A plot that a program asked for, ready to be sampled for any visible ranges.

use std::f64::consts::PI;
use std::rc::Rc;

use lunarsolve_kernels::numeric::NumericFunction;
use crate::plotting::contour::trace_contour;
use crate::plotting::curve::sample_curve;
use crate::plotting::fit::fit_equation;
use crate::plotting::glsl::compile_glsl_expression;
use crate::plotting::grid::{fit_color_range, sample_grid, Grid};
use crate::plotting::spherical::{build_spherical_surface, list_spherical_directions};
use crate::plotting::surface::{build_height_surface, build_implicit_surface, Mesh};
use crate::plotting::{choose_shown_range, choose_value_range, Range};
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
    /// The color of each point of the plane is f(x, y).
    Heatmap,
    /// The color of each point of a box is f(x, y, z).
    Volume,
    /// The distance from the origin is f(theta, phi).
    Spherical,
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
    /// Colors the surface that `function` gives.
    color: Option<NumericFunction>,
    pub gpu: Option<GpuFormula>,
}

impl PlotItem {
    fn set_time(&mut self, time: f64) {
        self.function.set_time(time);
        if let Some(color) = &mut self.color {
            color.set_time(time);
        }
    }

    /// Adds the value of the color formula at each vertex, if the item has one.
    fn color_surface(&mut self, mut mesh: Mesh) -> Mesh {
        if let Some(color) = &mut self.color {
            mesh.values = mesh.positions.iter().map(|point| color.evaluate_at(&point.map(f64::from)) as f32).collect();
        }
        mesh
    }
}

pub struct Plot {
    pub kind: PlotKind,
    /// The last name of curves and heights stands for the value of the formula.
    pub axis_names: Vec<Rc<str>>,
    pub ranges: Vec<Range>,
    /// The values that get the two end colors, for the plots that show values as colors.
    pub color_range: Option<Range>,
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
    Grid(Grid),
}

const CURVE_STEPS: usize = 1200;
const CONTOUR_STEPS: usize = 240;
const SURFACE_STEPS: usize = 72;
const HEIGHT_STEPS: usize = 140;
const HEATMAP_STEPS: usize = 240;
const VOLUME_STEPS: usize = 72;
const SPHERICAL_STEPS: usize = 120;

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
            "heatmap" => PlotKind::Heatmap,
            "volume" => PlotKind::Volume,
            "spherical" => PlotKind::Spherical,
            "complex" => PlotKind::Complex,
            "fractal" => PlotKind::Fractal,
            _ => return Err(invalid()),
        };
        let mut axis_names: Vec<Rc<str>> = read_list(names)
            .ok_or_else(invalid)?
            .iter()
            .map(|name| name.to_string().into())
            .collect();
        let input_count = match kind {
            PlotKind::Curves => 1,
            PlotKind::Contours | PlotKind::Heights | PlotKind::Heatmap | PlotKind::Spherical => 2,
            PlotKind::Surfaces | PlotKind::Volume => 3,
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
            let (text, latex, formula, color) = match &item[..] {
                [text, latex, formula] => (text, latex, formula, None),
                [text, latex, formula, color] => (text, latex, formula, Some(color)),
                _ => return Err(invalid()),
            };
            plot_items.push(PlotItem {
                text: text.format_for_reading(),
                latex: latex.format_for_reading(),
                function: NumericFunction::compile_formula(formula, input_names)?,
                color: color.map(|color| NumericFunction::compile_formula(color, input_names)).transpose()?,
                gpu: None,
            });
        }
        let given_ranges: Vec<Range> = read_list(ranges)
            .ok_or_else(invalid)?
            .iter()
            .map(|range| read_range(range).ok_or_else(invalid))
            .collect::<Result<_, _>>()?;
        if kind == PlotKind::Spherical {
            axis_names = ["x", "y", "z"].map(Rc::from).to_vec();
        }
        let mut plot = Plot {
            kind,
            axis_names,
            ranges: given_ranges,
            color_range: None,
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
        plot.color_range = plot.fit_colors();
        Ok(plot)
    }

    fn choose_input_ranges(&mut self) -> Vec<Range> {
        match self.kind {
            PlotKind::Curves => vec![Range {
                start: -10.0,
                end: 10.0,
            }],
            PlotKind::Heights | PlotKind::Heatmap => vec![Range { start: -5.0, end: 5.0 }; 2],
            PlotKind::Volume => vec![Range { start: -5.0, end: 5.0 }; 3],
            PlotKind::Spherical => self.fit_around_origin(),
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

    /// The same range for every axis, large enough for the longest radius.
    fn fit_around_origin(&mut self) -> Vec<Range> {
        let times = list_fitting_times(self.time);
        let mut reach = 0.0f64;
        for item in &mut self.items {
            for &time in &times {
                item.function.set_time(time);
                for direction in list_spherical_directions(SPHERICAL_STEPS / 2) {
                    let radius = item.function.evaluate_at(&direction).abs();
                    if radius.is_finite() {
                        reach = reach.max(radius);
                    }
                }
            }
        }
        let end = if reach > 0.0 { 1.04 * reach } else { 1.0 };
        vec![Range { start: -end, end }; 3]
    }

    /// The same colors for the whole animation. None for the plots that do not show values as colors.
    fn fit_colors(&mut self) -> Option<Range> {
        let mut chosen: Option<Range> = None;
        for item in &mut self.items {
            for time in list_fitting_times(self.time) {
                item.set_time(time);
                let range = match self.kind {
                    PlotKind::Heatmap => fit_color_range(&mut item.function, &self.ranges, 48),
                    PlotKind::Volume => fit_color_range(&mut item.function, &self.ranges, 24),
                    PlotKind::Spherical => {
                        let directions = [PI, 2.0 * PI].map(|end| Range { start: 0.0, end });
                        fit_color_range(item.color.as_mut()?, &directions, 48)
                    }
                    PlotKind::Surfaces if item.color.is_some() => {
                        let ranges: [Range; 3] = self.ranges.clone().try_into().ok()?;
                        let mesh = build_implicit_surface(&mut item.function, ranges, 40);
                        choose_shown_range(item.color_surface(mesh).values.into_iter().map(f64::from))
                    }
                    _ => return None,
                };
                chosen = Some(chosen.map_or(range, |known| known.include_value(range.start).include_value(range.end)));
            }
        }
        chosen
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
        let item = self.items.get_mut(index)?;
        item.set_time(time);
        let function = &mut item.function;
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
                let mesh = build_implicit_surface(function, wider, SURFACE_STEPS + 4);
                Shape::Mesh(item.color_surface(mesh))
            }
            (PlotKind::Heatmap, &[_, _]) => Shape::Grid(sample_grid(function, ranges, HEATMAP_STEPS)),
            (PlotKind::Volume, &[_, _, _]) => Shape::Grid(sample_grid(function, ranges, VOLUME_STEPS)),
            (PlotKind::Spherical, _) => {
                let mut mesh = build_spherical_surface(function, SPHERICAL_STEPS);
                if let Some(color) = &mut item.color {
                    mesh.values = list_spherical_directions(SPHERICAL_STEPS)
                        .map(|direction| color.evaluate_at(&direction) as f32)
                        .collect();
                }
                Shape::Mesh(mesh)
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
        color: None,
        gpu: Some(GpuFormula {
            glsl,
            iterations: iterations.unwrap_or(0).clamp(0, 5000) as u32,
            is_julia: names.len() == 1,
        }),
    }))
}
