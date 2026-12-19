//! Surfaces: equations with three unknowns, f(x, y, z) = 0, and heights, z = f(x, y).

use super::{choose_value_range, find_crossing, has_positive_side, Range};
use lunarsolve_kernels::numeric::NumericFunction;

#[derive(Debug, Default)]
pub struct Mesh {
    pub positions: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    pub triangles: Vec<[u32; 3]>,
    /// What the color of each vertex shows. Empty for a surface of one color.
    pub values: Vec<f32>,
}

const NO_VERTEX: u32 = u32::MAX;

/// Surface nets: every grid cell that the surface crosses gets one vertex, and every grid edge
/// that it crosses joins the vertices of the four cells around it.
pub fn build_implicit_surface(
    function: &mut NumericFunction,
    ranges: [Range; 3],
    count: usize,
) -> Mesh {
    let side = count + 1;
    let find_index = |cell: [usize; 3]| (cell[2] * side + cell[1]) * side + cell[0];
    let locate_corner = |corner: [usize; 3]| -> [f64; 3] {
        std::array::from_fn(|axis| ranges[axis].locate_step(corner[axis], count))
    };
    let mut values = Vec::with_capacity(side * side * side);
    for z in 0..side {
        for y in 0..side {
            for x in 0..side {
                values.push(function.evaluate_at(&locate_corner([x, y, z])));
            }
        }
    }

    // The crossing of each grid edge, summed into the cells around it.
    let mut sums = vec![([0.0f64; 3], 0u32); values.len()];
    let mut crossed_edges = Vec::new();
    for z in 0..side {
        for y in 0..side {
            for x in 0..side {
                let start = [x, y, z];
                let start_value = values[find_index(start)];
                for axis in 0..3 {
                    let mut end = start;
                    end[axis] += 1;
                    if end[axis] > count {
                        continue;
                    }
                    let end_value = values[find_index(end)];
                    if start_value.is_nan()
                        || end_value.is_nan()
                        || has_positive_side(start_value) == has_positive_side(end_value)
                    {
                        continue;
                    }
                    let Some(crossing) = find_crossing(
                        |point: &[f64; 3]| function.evaluate_at(point),
                        (locate_corner(start), start_value),
                        (locate_corner(end), end_value),
                    ) else {
                        continue;
                    };
                    let cells = list_cells_around_edge(start, axis);
                    for cell in cells.into_iter().flatten() {
                        if cell.iter().all(|&position| position < count) {
                            let (sum, amount) = &mut sums[find_index(cell)];
                            for (total, part) in sum.iter_mut().zip(crossing) {
                                *total += part;
                            }
                            *amount += 1;
                        }
                    }
                    crossed_edges.push((start, axis, has_positive_side(start_value)));
                }
            }
        }
    }

    let mut mesh = Mesh::default();
    let cell_size: [f64; 3] = std::array::from_fn(|axis| ranges[axis].get_size() / count as f64);
    let vertices: Vec<u32> = sums
        .iter()
        .map(|(sum, amount)| {
            if *amount == 0 {
                return NO_VERTEX;
            }
            let average = sum.map(|total| total / f64::from(*amount));
            let (position, normal) = settle_on_surface(function, average, cell_size);
            mesh.positions.push(position.map(|part| part as f32));
            mesh.normals.push(normal.map(|part| part as f32));
            (mesh.positions.len() - 1) as u32
        })
        .collect();

    for (start, axis, starts_positive) in crossed_edges {
        let corners = list_cells_around_edge(start, axis).map(|cell| match cell {
            Some(cell) if cell.iter().all(|&position| position < count) => {
                vertices[find_index(cell)]
            }
            _ => NO_VERTEX,
        });
        if corners.contains(&NO_VERTEX) {
            continue;
        }
        let [a, b, c, d] = corners;
        // Triangles turn counterclockwise when seen from the positive side.
        if starts_positive {
            mesh.triangles.extend([[a, c, b], [a, d, c]]);
        } else {
            mesh.triangles.extend([[a, b, c], [a, c, d]]);
        }
    }
    mesh
}

/// The four cells that share a grid edge, in order around it. None falls outside the grid.
fn list_cells_around_edge(start: [usize; 3], axis: usize) -> [Option<[usize; 3]>; 4] {
    let (first, second) = ((axis + 1) % 3, (axis + 2) % 3);
    [(1, 1), (0, 1), (0, 0), (1, 0)].map(|(first_step, second_step)| {
        let mut cell = start;
        cell[first] = cell[first].checked_sub(first_step)?;
        cell[second] = cell[second].checked_sub(second_step)?;
        Some(cell)
    })
}

/// Moves a point onto the surface along the gradient, but not out of its cell. Returns the
/// point and the direction in which the function grows.
fn settle_on_surface(
    function: &mut NumericFunction,
    start: [f64; 3],
    cell_size: [f64; 3],
) -> ([f64; 3], [f64; 3]) {
    let mut point = start;
    for _ in 0..3 {
        let value = function.evaluate_at(&point);
        let gradient = measure_gradient(function, point, cell_size);
        let steepness: f64 = gradient.iter().map(|part| part * part).sum();
        if !value.is_finite() || !steepness.is_finite() || steepness == 0.0 {
            break;
        }
        for axis in 0..3 {
            let moved = point[axis] - gradient[axis] * value / steepness;
            let reach = cell_size[axis] / 2.0;
            point[axis] = moved.clamp(start[axis] - reach, start[axis] + reach);
        }
    }
    let gradient = measure_gradient(function, point, cell_size);
    let length = gradient.iter().map(|part| part * part).sum::<f64>().sqrt();
    let normal = if length.is_finite() && length > 0.0 {
        gradient.map(|part| part / length)
    } else {
        [0.0, 0.0, 1.0]
    };
    (point, normal)
}

fn measure_gradient(
    function: &mut NumericFunction,
    point: [f64; 3],
    cell_size: [f64; 3],
) -> [f64; 3] {
    std::array::from_fn(|axis| {
        let step = cell_size[axis] * 1e-3;
        let (mut before, mut after) = (point, point);
        before[axis] -= step;
        after[axis] += step;
        (function.evaluate_at(&after) - function.evaluate_at(&before)) / (2.0 * step)
    })
}

/// Returns the mesh of z = f(x, y), and the range of z that it shows.
pub fn build_height_surface(
    function: &mut NumericFunction,
    ranges: [Range; 2],
    count: usize,
) -> (Mesh, Range) {
    let side = count + 1;
    let mut mesh = Mesh::default();
    let mut heights = Vec::with_capacity(side * side);
    let steps = ranges.map(|range| range.get_size() / count as f64 * 1e-3);
    for row in 0..side {
        for column in 0..side {
            let x = ranges[0].locate_step(column, count);
            let y = ranges[1].locate_step(row, count);
            let z = function.evaluate_at(&[x, y]);
            let slope_x = (function.evaluate_at(&[x + steps[0], y])
                - function.evaluate_at(&[x - steps[0], y]))
                / (2.0 * steps[0]);
            let slope_y = (function.evaluate_at(&[x, y + steps[1]])
                - function.evaluate_at(&[x, y - steps[1]]))
                / (2.0 * steps[1]);
            let length = (slope_x * slope_x + slope_y * slope_y + 1.0).sqrt();
            let normal = if length.is_finite() {
                [-slope_x / length, -slope_y / length, 1.0 / length]
            } else {
                [0.0, 0.0, 1.0]
            };
            mesh.positions.push([x, y, z].map(|part| part as f32));
            mesh.normals.push(normal.map(|part| part as f32));
            heights.push(z);
        }
    }
    let shown = choose_value_range(heights.iter().copied());
    let is_visible = |index: usize| heights[index] >= shown.start && heights[index] <= shown.end;
    // A cell that climbs through most of the picture is a jump, not a slope.
    let is_joined = |a: usize, b: usize, c: usize| {
        let corners = [heights[a], heights[b], heights[c]];
        let highest = corners.iter().copied().fold(f64::MIN, f64::max);
        let lowest = corners.iter().copied().fold(f64::MAX, f64::min);
        // Parts beyond the range are cut later, so that the border is straight.
        corners.iter().all(|height| height.is_finite())
            && (is_visible(a) || is_visible(b) || is_visible(c))
            && highest - lowest < 0.8 * shown.get_size()
    };
    for row in 0..count {
        for column in 0..count {
            let a = row * side + column;
            let (b, c, d) = (a + 1, a + side + 1, a + side);
            for [first, second, third] in [[a, b, c], [a, c, d]] {
                if is_joined(first, second, third) {
                    mesh.triangles
                        .push([first as u32, second as u32, third as u32]);
                }
            }
        }
    }
    // WebGL has no use for the infinite corners, which no triangle uses.
    for position in &mut mesh.positions {
        if !position[2].is_finite() {
            position[2] = 0.0;
        }
    }
    (mesh, shown)
}
