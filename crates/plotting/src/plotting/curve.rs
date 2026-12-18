//! y = f(x)

use super::Range;
use lunarsolve_kernels::numeric::NumericFunction;

/// Returns the points of the curve. A point with a NaN y lifts the pen.
pub fn sample_curve(function: &mut NumericFunction, range: Range, count: usize) -> Vec<[f64; 2]> {
    let mut evaluate = |x: f64| [x, function.evaluate_at(&[x])];
    let samples: Vec<[f64; 2]> = (0..=count)
        .map(|step| evaluate(range.locate_step(step, count)))
        .collect();
    let mut points = Vec::with_capacity(samples.len());
    for (index, &sample) in samples.iter().enumerate() {
        if let Some(&previous) = index.checked_sub(1).and_then(|index| samples.get(index)) {
            match (previous[1].is_finite(), sample[1].is_finite()) {
                (true, true) => {
                    if let Some((left, right)) = find_jump(&mut evaluate, previous, sample) {
                        points.extend([left, [left[0], f64::NAN], right]);
                    }
                }
                // sqrt(x) must reach 0, even if no sample falls there.
                (true, false) => points.push(find_edge(&mut evaluate, previous, sample)),
                (false, true) => points.push(find_edge(&mut evaluate, sample, previous)),
                (false, false) => {}
            }
        }
        points.push(if sample[1].is_finite() {
            sample
        } else {
            [sample[0], f64::NAN]
        });
    }
    points
}

/// Follows the half with the larger change. A continuous function ends with almost no change,
/// and a jump keeps its size. Returns the points on both sides of a jump.
fn find_jump(
    evaluate: &mut impl FnMut(f64) -> [f64; 2],
    mut left: [f64; 2],
    mut right: [f64; 2],
) -> Option<([f64; 2], [f64; 2])> {
    let initial_change = (right[1] - left[1]).abs();
    for _ in 0..40 {
        let middle = evaluate((left[0] + right[0]) / 2.0);
        if !middle[1].is_finite() {
            return Some((left, right));
        }
        let left_change = (middle[1] - left[1]).abs();
        let right_change = (right[1] - middle[1]).abs();
        // Most intervals are smooth, and stop here.
        if left_change.max(right_change) <= 0.6 * initial_change && initial_change.is_finite() {
            return None;
        }
        if left_change > right_change {
            right = middle;
        } else {
            left = middle;
        }
    }
    let final_change = (right[1] - left[1]).abs();
    // Rounding makes a flat line jump by the last digit.
    let noise = 1e-9 * left[1].abs().max(right[1].abs());
    (final_change > 0.5 * initial_change && final_change > noise).then_some((left, right))
}

/// Returns the last point with a value, on the way to one without.
fn find_edge(
    evaluate: &mut impl FnMut(f64) -> [f64; 2],
    mut inside: [f64; 2],
    outside: [f64; 2],
) -> [f64; 2] {
    let mut outside = outside[0];
    for _ in 0..40 {
        let middle = evaluate((inside[0] + outside) / 2.0);
        if middle[1].is_finite() {
            inside = middle;
        } else {
            outside = middle[0];
        }
    }
    inside
}
