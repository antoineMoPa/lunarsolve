//! Equations with two unknowns: the line where f(x, y) = 0, with marching squares.

use super::{find_crossing, has_positive_side, Range};
use lunarsolve_kernels::numeric::NumericFunction;

type Corner = ([f64; 2], f64);

/// Returns pairs of points: each pair is one segment.
pub fn trace_contour(
    function: &mut NumericFunction,
    ranges: [Range; 2],
    count: usize,
) -> Vec<[f64; 2]> {
    let mut evaluate = |point: &[f64; 2]| function.evaluate_at(point);
    let mut build_row = |row: usize| -> Vec<Corner> {
        let y = ranges[1].locate_step(row, count);
        (0..=count)
            .map(|column| {
                let point = [ranges[0].locate_step(column, count), y];
                (point, evaluate(&point))
            })
            .collect()
    };
    let rows: Vec<Vec<Corner>> = (0..=count).map(&mut build_row).collect();

    let mut segments = Vec::new();
    for pair in rows.windows(2) {
        for column in 0..count {
            // Around the cell, so that each corner shares an edge with the next.
            let corners = [
                pair[0][column],
                pair[0][column + 1],
                pair[1][column + 1],
                pair[1][column],
            ];
            if corners.iter().any(|corner| corner.1.is_nan()) {
                continue;
            }
            let crossings: Vec<(usize, [f64; 2])> = (0..4)
                .filter(|&edge| {
                    let next = corners[(edge + 1) % 4];
                    has_positive_side(corners[edge].1) != has_positive_side(next.1)
                })
                .filter_map(|edge| {
                    let next = corners[(edge + 1) % 4];
                    find_crossing(&mut evaluate, corners[edge], next).map(|point| (edge, point))
                })
                .collect();
            match crossings[..] {
                [(_, a), (_, b)] => segments.extend([a, b]),
                [(_, a), (_, b), (_, c), (_, d)] => {
                    // Two lines cross the cell. The center tells which corners they separate.
                    let center =
                        std::array::from_fn(|axis| (corners[0].0[axis] + corners[2].0[axis]) / 2.0);
                    let joins_first_corner =
                        has_positive_side(evaluate(&center)) == has_positive_side(corners[0].1);
                    segments.extend(if joins_first_corner {
                        [a, b, c, d]
                    } else {
                        [d, a, b, c]
                    });
                }
                _ => {}
            }
        }
    }
    segments
}
