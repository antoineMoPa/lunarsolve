//! Surfaces around the origin: a radius for each direction.

use std::f64::consts::PI;

use super::surface::Mesh;
use lunarsolve_kernels::numeric::NumericFunction;

/// `radius` takes theta, the angle from the z axis, and phi, the angle around it. `count` is the
/// number of steps from pole to pole, and half the number around.
pub fn build_spherical_surface(radius: &mut NumericFunction, count: usize) -> Mesh {
    let around = 2 * count;
    let step = PI / count as f64 * 1e-3;
    let mut mesh = Mesh::default();
    for row in 0..=count {
        // At a pole, every phi is the same point, which has no slope along phi.
        let theta = (PI * row as f64 / count as f64).clamp(step, PI - step);
        for column in 0..=around {
            let phi = 2.0 * PI * column as f64 / around as f64;
            let mut place = |theta: f64, phi: f64| {
                let distance = radius.evaluate_at(&[theta, phi]);
                [
                    distance * theta.sin() * phi.cos(),
                    distance * theta.sin() * phi.sin(),
                    distance * theta.cos(),
                ]
            };
            let position = place(theta, phi);
            let along_theta = subtract_vectors(place(theta + step, phi), place(theta - step, phi));
            let along_phi = subtract_vectors(place(theta, phi + step), place(theta, phi - step));
            mesh.positions.push(position.map(|part| part as f32));
            mesh.normals.push(find_normal(along_theta, along_phi).map(|part| part as f32));
        }
    }
    let side = around + 1;
    for row in 0..count {
        for column in 0..around {
            let a = row * side + column;
            let (b, c, d) = (a + side, a + side + 1, a + 1);
            for corners in [[a, b, c], [a, c, d]] {
                if corners.iter().all(|&corner| is_finite_point(mesh.positions[corner])) {
                    mesh.triangles.push(corners.map(|corner| corner as u32));
                }
            }
        }
    }
    // WebGL has no use for the infinite corners, which no triangle uses.
    for position in &mut mesh.positions {
        if !is_finite_point(*position) {
            *position = [0.0; 3];
        }
    }
    mesh
}

/// The direction (theta, phi) of each vertex, in the order of `build_spherical_surface`.
pub fn list_spherical_directions(count: usize) -> impl Iterator<Item = [f64; 2]> {
    let step = PI / count as f64;
    (0..=count).flat_map(move |row| (0..=2 * count).map(move |column| [row as f64 * step, column as f64 * step]))
}

fn is_finite_point(point: [f32; 3]) -> bool {
    point.iter().all(|part| part.is_finite())
}

fn subtract_vectors(left: [f64; 3], right: [f64; 3]) -> [f64; 3] {
    std::array::from_fn(|axis| left[axis] - right[axis])
}

fn find_normal(first: [f64; 3], second: [f64; 3]) -> [f64; 3] {
    let cross: [f64; 3] = std::array::from_fn(|axis| {
        let (next, last) = ((axis + 1) % 3, (axis + 2) % 3);
        first[next] * second[last] - first[last] * second[next]
    });
    let length = cross.iter().map(|part| part * part).sum::<f64>().sqrt();
    if length.is_finite() && length > 0.0 {
        cross.map(|part| part / length)
    } else {
        [0.0, 0.0, 1.0]
    }
}
