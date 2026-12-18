//! Finds ranges that show a whole equation.

use super::{has_positive_side, Range};
use lunarsolve_kernels::numeric::NumericFunction;

/// For shapes without an end, like a line.
const USUAL_RANGE: Range = Range {
    start: -5.0,
    end: 5.0,
};

/// Tries a few sizes, and zooms on the shape if it ends inside one of them.
pub fn fit_equation<const AXES: usize>(function: &mut NumericFunction) -> [Range; AXES] {
    for size in [10.0, 1.0, 100.0] {
        let whole = [Range {
            start: -size,
            end: size,
        }; AXES];
        let Some(extent) = find_extent(function, whole) else {
            continue;
        };
        if touches_border(&extent, &whole) {
            break;
        }
        // The second pass has a finer grid, so it measures better.
        let closer = extent.map(|range| range.add_margin(0.1));
        let extent = find_extent(function, closer).unwrap_or(extent);
        return keep_proportions(extent);
    }
    [USUAL_RANGE; AXES]
}

/// The box around every cell where the function changes sign.
fn find_extent<const AXES: usize>(
    function: &mut NumericFunction,
    ranges: [Range; AXES],
) -> Option<[Range; AXES]> {
    let count: usize = if AXES == 2 { 160 } else { 40 };
    let side = count + 1;
    let total = side.pow(AXES as u32);
    let split_index = |index: usize| -> [usize; AXES] {
        std::array::from_fn(|axis| index / side.pow(axis as u32) % side)
    };
    let signs: Vec<Option<bool>> = (0..total)
        .map(|index| {
            let corner = split_index(index);
            let point: [f64; AXES] =
                std::array::from_fn(|axis| ranges[axis].locate_step(corner[axis], count));
            let value = function.evaluate_at(&point);
            (!value.is_nan()).then(|| has_positive_side(value))
        })
        .collect();

    let mut lowest = [usize::MAX; AXES];
    let mut highest = [0; AXES];
    for index in 0..total {
        let corner = split_index(index);
        for axis in 0..AXES {
            if corner[axis] == count {
                continue;
            }
            let next = index + side.pow(axis as u32);
            if let (Some(a), Some(b)) = (signs[index], signs[next]) {
                if a != b {
                    for other in 0..AXES {
                        let end = corner[other] + usize::from(other == axis);
                        lowest[other] = lowest[other].min(corner[other]);
                        highest[other] = highest[other].max(end);
                    }
                }
            }
        }
    }
    (lowest[0] != usize::MAX).then(|| {
        std::array::from_fn(|axis| Range {
            start: ranges[axis].locate_step(lowest[axis], count),
            end: ranges[axis].locate_step(highest[axis], count),
        })
    })
}

fn touches_border<const AXES: usize>(extent: &[Range; AXES], whole: &[Range; AXES]) -> bool {
    extent
        .iter()
        .zip(whole)
        .any(|(inner, outer)| inner.start <= outer.start || inner.end >= outer.end)
}

/// Gives every axis the size of the largest one, so that a circle stays round.
fn keep_proportions<const AXES: usize>(ranges: [Range; AXES]) -> [Range; AXES] {
    let largest = ranges
        .iter()
        .map(|range| range.get_size())
        .fold(0.0, f64::max)
        * 1.15;
    ranges.map(|range| {
        let center = (range.start + range.end) / 2.0;
        Range {
            start: center - largest / 2.0,
            end: center + largest / 2.0,
        }
    })
}
