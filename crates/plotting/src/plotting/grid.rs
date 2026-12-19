//! Values on a regular grid, for heat maps: flat ones and boxes.

use super::{choose_value_range, measure_ends, Range};
use lunarsolve_kernels::numeric::NumericFunction;

/// The values at every point of a grid, the first axis fastest. NaN where there is none.
pub struct Grid {
    /// How many points each axis has.
    pub sides: Vec<usize>,
    pub values: Vec<f32>,
}

/// Samples the box that the ranges make, with `count` steps along each axis.
pub fn sample_grid(function: &mut NumericFunction, ranges: &[Range], count: usize) -> Grid {
    let side = count + 1;
    let mut point = vec![0.0; ranges.len()];
    let values = (0..side.pow(ranges.len() as u32))
        .map(|index| {
            let mut rest = index;
            for (position, range) in point.iter_mut().zip(ranges) {
                *position = range.locate_step(rest % side, count);
                rest /= side;
            }
            function.evaluate_at(&point) as f32
        })
        .collect();
    Grid { sides: vec![side; ranges.len()], values }
}

/// Picks the values that get the two end colors. A peak between the points counts in full, but a
/// spike like 1/x, which has no end, is left out.
pub fn fit_color_range(function: &mut NumericFunction, ranges: &[Range], count: usize) -> Range {
    let Grid { sides, values } = sample_grid(function, ranges, count);
    let values: Vec<f64> = values.into_iter().map(f64::from).collect();
    let Some(sampled) = measure_ends(values.iter().copied()) else {
        return Range { start: -1.0, end: 1.0 };
    };
    let mut whole = sampled;
    for (extreme, sign) in [(sampled.start, -1.0), (sampled.end, 1.0)] {
        let index = values.iter().position(|value| *value == extreme).unwrap_or(0);
        let mut rest = index;
        let start = ranges.iter().zip(&sides).map(|(range, side)| {
            let place = range.locate_step(rest % side, count);
            rest /= side;
            place
        });
        let start = start.collect();
        let reached = climb_from_point(|point| sign * function.evaluate_at(point), start, ranges, count);
        if !reached.is_finite() || (reached - sign * extreme).abs() > 10.0 * sampled.widen_if_flat().get_size() {
            return choose_value_range(values.iter().copied());
        }
        whole = whole.include_value(sign * reached);
    }
    whole.widen_if_flat()
}

/// Walks uphill with smaller and smaller steps, and returns the highest value.
fn climb_from_point(
    mut evaluate: impl FnMut(&[f64]) -> f64,
    mut point: Vec<f64>,
    ranges: &[Range],
    count: usize,
) -> f64 {
    let mut highest = evaluate(&point);
    let mut step = 1.0 / count as f64;
    for _ in 0..14 {
        for axis in 0..point.len() {
            for direction in [-1.0, 1.0] {
                let before = point[axis];
                let range = ranges[axis];
                point[axis] = (before + direction * step * range.get_size()).clamp(range.start, range.end);
                let value = evaluate(&point);
                if value > highest {
                    highest = value;
                } else {
                    point[axis] = before;
                }
            }
        }
        step /= 2.0;
    }
    highest
}
