//! Dense linear systems, and linear systems that change with time: G·x + C·x' = B·u(t).
//! Nothing here knows a domain: the matrices come from lisp (node equations of a circuit,
//! springs and masses, heat between cells...).
//!
//!   (solve-linear-system A b)                       x with A·x = b, as floats
//!   (solve-linear-system A b A-imaginary b-imaginary)   complex: (list x-real x-imaginary)
//!   (step-linear-system G C B inputs h count substeps O options)
//!       from x = 0, BDF2 steps of h. inputs: one floats per column of B, its value at h, 2h, ...
//!       Returns one floats per row of O: O·x at 0, then every `substeps` steps, `count` in all.
//!       options, optional: another start, and parts of G that switch (system_options.rs).
//!   (solve-periodic-linear-system G C B inputs period O)
//!       the periodic steady state: inputs sampled n times over one period, each harmonic solved
//!       with G + jωC. Returns one floats per row of O, n samples over the period.
//!
//! A matrix is a list of rows; a row is floats or a list of numbers.

use std::f64::consts::TAU;
use std::rc::Rc;

use crate::floats::{build_floats_value, read_floats};
use crate::signal::fft::{transform, Complex};
use crate::system_options::{read_run_options, SwitchedFactors};
use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

pub static NATIVES: [NativeFunction; 3] = [
    NativeFunction { name: "solve-linear-system", call: solve_linear_system },
    NativeFunction { name: "step-linear-system", call: step_linear_system },
    NativeFunction { name: "solve-periodic-linear-system", call: solve_periodic_linear_system },
];

/// The most steps `step-linear-system` takes in one call.
pub const MAXIMUM_STEPS: usize = 2_000_000;
const NO_SINGLE_SOLUTION: &str = "the linear system has no single solution";

/// A square matrix, row by row.
pub(crate) struct Matrix {
    pub rows: usize,
    pub columns: usize,
    pub cells: Vec<f64>,
}

impl Matrix {
    pub fn get(&self, row: usize, column: usize) -> f64 {
        self.cells[row * self.columns + column]
    }

    /// self·vector, into `result`.
    pub fn multiply_into(&self, vector: &[f64], result: &mut [f64]) {
        for (row, slot) in result.iter_mut().enumerate() {
            let cells = &self.cells[row * self.columns..(row + 1) * self.columns];
            *slot = cells.iter().zip(vector).map(|(a, b)| a * b).sum();
        }
    }
}

pub(crate) fn read_matrix(value: &Value, name: &str, what: &str) -> Result<Matrix, String> {
    let rows = read_list_items(value).ok_or_else(|| format!("{name}: {what} is a list of rows, got {value}"))?;
    let rows: Vec<Rc<[f64]>> =
        rows.iter().map(read_floats).collect::<Result<_, _>>().map_err(|e| format!("{name}: {what}: {e}"))?;
    let columns = rows.first().map_or(0, |row| row.len());
    if rows.iter().any(|row| row.len() != columns) {
        return Err(format!("{name}: the rows of {what} differ in length"));
    }
    Ok(Matrix { rows: rows.len(), columns, cells: rows.iter().flat_map(|row| row.iter().copied()).collect() })
}

/// The items of a plain list, or of a math list ([] ...).
pub(crate) fn read_list_items(value: &Value) -> Option<Vec<Value>> {
    let Value::List(list) = value else { return None };
    let items = list.copy_to_vec();
    match items.first() {
        Some(Value::Symbol(head)) if &**head == "[]" => Some(items[1..].to_vec()),
        _ => Some(items),
    }
}

fn read_vectors(value: &Value, name: &str, what: &str) -> Result<Vec<Rc<[f64]>>, String> {
    let items = read_list_items(value).ok_or_else(|| format!("{name}: {what} is a list of floats, got {value}"))?;
    items.iter().map(read_floats).collect::<Result<_, _>>().map_err(|e| format!("{name}: {what}: {e}"))
}

pub(crate) fn read_positive_number(value: &Value, name: &str, what: &str) -> Result<f64, String> {
    match value {
        Value::Number(number) if number.to_float() > 0.0 => Ok(number.to_float()),
        other => Err(format!("{name}: {what} is a number above 0, got {other}")),
    }
}

pub(crate) fn read_count(value: &Value, name: &str, what: &str) -> Result<usize, String> {
    match value {
        Value::Number(number) => number.to_index().ok_or_else(|| format!("{name}: {what} is a whole number, got {value}")),
        other => Err(format!("{name}: {what} is a whole number, got {other}")),
    }
}

/// A square matrix factored as L·U with row swaps, to solve many right-hand sides.
pub struct FactoredMatrix {
    size: usize,
    cells: Vec<Complex>,
    swaps: Vec<usize>,
}

fn measure_size(number: Complex) -> f64 {
    number.re.abs() + number.im.abs()
}

impl FactoredMatrix {
    pub fn factor_matrix(size: usize, mut cells: Vec<Complex>) -> Result<FactoredMatrix, String> {
        let mut swaps = Vec::with_capacity(size);
        for column in 0..size {
            let pivot = (column..size)
                .max_by(|a, b| measure_size(cells[a * size + column]).total_cmp(&measure_size(cells[b * size + column])))
                .unwrap_or(column);
            if measure_size(cells[pivot * size + column]) < 1e-300 {
                return Err(NO_SINGLE_SOLUTION.to_string());
            }
            if pivot != column {
                for index in 0..size {
                    cells.swap(pivot * size + index, column * size + index);
                }
            }
            swaps.push(pivot);
            let diagonal = cells[column * size + column];
            for row in column + 1..size {
                let factor = cells[row * size + column].divide(diagonal).unwrap_or(Complex::ZERO);
                cells[row * size + column] = factor;
                if factor == Complex::ZERO {
                    continue;
                }
                for index in column + 1..size {
                    let change = factor.multiply(cells[column * size + index]);
                    cells[row * size + index] = cells[row * size + index].add(change.negate());
                }
            }
        }
        Ok(FactoredMatrix { size, cells, swaps })
    }

    /// Replaces `target` (b) by x, with A·x = b.
    pub fn solve_factored_system(&self, target: &mut [Complex]) {
        let size = self.size;
        for (column, pivot) in self.swaps.iter().enumerate() {
            target.swap(column, *pivot);
        }
        for row in 0..size {
            let mut total = target[row];
            for column in 0..row {
                total = total.add(self.cells[row * size + column].multiply(target[column]).negate());
            }
            target[row] = total;
        }
        for row in (0..size).rev() {
            let mut total = target[row];
            for column in row + 1..size {
                total = total.add(self.cells[row * size + column].multiply(target[column]).negate());
            }
            target[row] = total.divide(self.cells[row * size + row]).unwrap_or(Complex::ZERO);
        }
    }
}

/// a·G + b·C as complex cells.
fn combine_matrices(g: &Matrix, c: &Matrix, a: Complex, b: Complex) -> Vec<Complex> {
    g.cells.iter().zip(&c.cells).map(|(g, c)| a.scale(*g).add(b.scale(*c))).collect()
}

fn expect_square(matrix: &Matrix, size: usize, name: &str, what: &str) -> Result<(), String> {
    if matrix.rows != size || matrix.columns != size {
        return Err(format!("{name}: {what} is {}x{}, the system has {size} unknowns", matrix.rows, matrix.columns));
    }
    Ok(())
}

fn solve_linear_system(arguments: &[Value]) -> Result<Value, String> {
    let name = "solve-linear-system";
    let (matrix, target, imaginary) = match arguments {
        [matrix, target] => (matrix, target, None),
        [matrix, target, matrix_imaginary, target_imaginary] => {
            (matrix, target, Some((matrix_imaginary, target_imaginary)))
        }
        _ => return Err(format!("{name}: expects a matrix and a vector, and their imaginary parts if complex")),
    };
    let real = read_matrix(matrix, name, "the matrix")?;
    let size = real.rows;
    expect_square(&real, size, name, "the matrix")?;
    let target_real = read_floats(target)?;
    if target_real.len() != size {
        return Err(format!("{name}: the vector has {} numbers for {size} unknowns", target_real.len()));
    }
    let (imaginary_cells, target_imaginary) = match imaginary {
        Some((matrix, target)) => {
            let matrix = read_matrix(matrix, name, "the imaginary matrix")?;
            expect_square(&matrix, size, name, "the imaginary matrix")?;
            let target = read_floats(target)?;
            if target.len() != size {
                return Err(format!("{name}: the imaginary vector has {} numbers for {size} unknowns", target.len()));
            }
            (matrix.cells, target.to_vec())
        }
        None => (vec![0.0; size * size], vec![0.0; size]),
    };
    let cells = real.cells.iter().zip(&imaginary_cells).map(|(re, im)| Complex::new(*re, *im)).collect();
    let mut solution: Vec<Complex> =
        target_real.iter().zip(&target_imaginary).map(|(re, im)| Complex::new(*re, *im)).collect();
    FactoredMatrix::factor_matrix(size, cells)?.solve_factored_system(&mut solution);
    let real_part = build_floats_value(solution.iter().map(|number| number.re).collect());
    if imaginary.is_none() {
        return Ok(real_part);
    }
    let imaginary_part = build_floats_value(solution.iter().map(|number| number.im).collect());
    Ok(Value::List(vec![real_part, imaginary_part].into()))
}

/// G, C, B, the inputs and O, checked against each other.
pub(crate) struct System {
    pub g: Matrix,
    pub c: Matrix,
    pub b: Matrix,
    pub inputs: Vec<Rc<[f64]>>,
    pub observe: Matrix,
}

pub(crate) fn read_system(name: &str, g: &Value, c: &Value, b: &Value, inputs: &Value, observe: &Value) -> Result<System, String> {
    let g = read_matrix(g, name, "G")?;
    let size = g.rows;
    expect_square(&g, size, name, "G")?;
    let c = read_matrix(c, name, "C")?;
    expect_square(&c, size, name, "C")?;
    let b = read_matrix(b, name, "B")?;
    let inputs = read_vectors(inputs, name, "the inputs")?;
    let input_count = if b.rows == 0 { 0 } else { b.columns };
    if b.rows != size || input_count != inputs.len() {
        return Err(format!("{name}: B needs {size} rows and one column per input ({})", inputs.len()));
    }
    let observe = read_matrix(observe, name, "O")?;
    if observe.rows > 0 && observe.columns != size {
        return Err(format!("{name}: O needs {size} columns"));
    }
    Ok(System { g, c, b, inputs, observe })
}

/// B·u at one step: `read_input(k)` gives input k.
fn add_inputs(system: &System, read_input: impl Fn(usize) -> Complex, target: &mut [Complex]) {
    for (row, slot) in target.iter_mut().enumerate() {
        for input in 0..system.inputs.len() {
            let factor = system.b.get(row, input);
            if factor != 0.0 {
                *slot = slot.add(read_input(input).scale(factor));
            }
        }
    }
}

/// (step-linear-system G C B inputs h count substeps O options): BDF2 from the start. The matrix
/// G + 1.5/h·C stays the same while no switch moves, so it is factored once for each switch state.
fn step_linear_system(arguments: &[Value]) -> Result<Value, String> {
    let name = "step-linear-system";
    let [g, c, b, inputs, step, count, substeps, observe, options @ ..] = arguments else {
        return Err(format!("{name}: expects G, C, B, inputs, a step, a count, substeps, O and options"));
    };
    if options.len() > 1 {
        return Err(format!("{name}: expects G, C, B, inputs, a step, a count, substeps, O and options"));
    }
    let system = read_system(name, g, c, b, inputs, observe)?;
    let h = read_positive_number(step, name, "the step")?;
    let count = read_count(count, name, "the count")?;
    let substeps = read_count(substeps, name, "the substeps")?.max(1);
    let total = count.saturating_sub(1).saturating_mul(substeps);
    if total > MAXIMUM_STEPS {
        return Err(format!("{name}: {total} steps, more than {MAXIMUM_STEPS}"));
    }
    if let Some(short) = system.inputs.iter().find(|input| input.len() < total) {
        return Err(format!("{name}: an input has {} values for {total} steps", short.len()));
    }
    let size = system.g.rows;
    let options = read_run_options(options.first(), name, size, total)?;
    let base: Vec<f64> = system.g.cells.iter().zip(&system.c.cells).map(|(g, c)| g + 1.5 / h * c).collect();
    let mut factors = SwitchedFactors::new(base, &options.switches);
    // The solutions one and two steps back. Before the start, the system stood still.
    let start = options.start.as_deref().map_or_else(|| vec![0.0; size], <[f64]>::to_vec);
    let mut previous = start.clone();
    let mut before = start;
    let mut history = vec![0.0; size];
    let mut pushed = vec![0.0; size];
    let mut target = vec![Complex::ZERO; size];
    let mut observed = vec![0.0; system.observe.rows];
    let mut outputs: Vec<Vec<f64>> = vec![Vec::with_capacity(count); system.observe.rows];
    if count > 0 {
        system.observe.multiply_into(&previous, &mut observed);
        outputs.iter_mut().zip(&observed).for_each(|(output, value)| output.push(*value));
    }
    for index in 0..total {
        // C/h·(2·x[n-1] - x[n-2]/2) carries the past into this step.
        for ((slot, now), old) in history.iter_mut().zip(&previous).zip(&before) {
            *slot = (2.0 * now - 0.5 * old) / h;
        }
        system.c.multiply_into(&history, &mut pushed);
        for (slot, push) in target.iter_mut().zip(&pushed) {
            *slot = Complex::new(*push, 0.0);
        }
        add_inputs(&system, |input| Complex::new(system.inputs[input][index], 0.0), &mut target);
        factors.find_factors(index)?.solve_factored_system(&mut target);
        std::mem::swap(&mut before, &mut previous);
        for (slot, value) in previous.iter_mut().zip(&target) {
            *slot = value.re;
        }
        if (index + 1) % substeps == 0 {
            system.observe.multiply_into(&previous, &mut observed);
            for (output, value) in outputs.iter_mut().zip(&observed) {
                output.push(*value);
            }
        }
    }
    Ok(Value::List(outputs.into_iter().map(build_floats_value).collect::<Vec<_>>().into()))
}

/// (solve-periodic-linear-system G C B inputs period O): each harmonic k/period of the inputs is
/// solved with G + jωC, then the harmonics of O·x add up again by an inverse FFT.
fn solve_periodic_linear_system(arguments: &[Value]) -> Result<Value, String> {
    let name = "solve-periodic-linear-system";
    let [g, c, b, inputs, period, observe] = arguments else {
        return Err(format!("{name}: expects G, C, B, inputs, a period and O"));
    };
    let system = read_system(name, g, c, b, inputs, observe)?;
    let period = read_positive_number(period, name, "the period")?;
    let count = system.inputs.first().map_or(1, |input| input.len()).max(1);
    if system.inputs.iter().any(|input| input.len() != count) {
        return Err(format!("{name}: the inputs differ in length"));
    }
    let spectra: Vec<Vec<Complex>> = system
        .inputs
        .iter()
        .map(|input| transform(&input.iter().map(|value| Complex::new(*value, 0.0)).collect::<Vec<_>>(), false))
        .collect();
    let size = system.g.rows;
    let mut output_spectra = vec![vec![Complex::ZERO; count]; system.observe.rows];
    let mut target = vec![Complex::ZERO; size];
    // Harmonics this much below the largest are rounding: a sine has no DC, though its samples
    // add up to 1e-14 or so. Solving them would trip on an inductor across a source.
    let peak = spectra.iter().flatten().fold(0.0f64, |peak, value| peak.max(measure_size(*value)));
    let floor = 1e-15f64.max(peak * 1e-12);
    for harmonic in 0..=count / 2 {
        if spectra.iter().all(|spectrum| measure_size(spectrum[harmonic]) < floor) {
            continue;
        }
        let omega = TAU * harmonic as f64 / period;
        let matrix = combine_matrices(&system.g, &system.c, Complex::ONE, Complex::new(0.0, omega));
        target.iter_mut().for_each(|slot| *slot = Complex::ZERO);
        add_inputs(&system, |input| spectra[input][harmonic], &mut target);
        FactoredMatrix::factor_matrix(size, matrix)?.solve_factored_system(&mut target);
        for (row, spectrum) in output_spectra.iter_mut().enumerate() {
            let response = (0..size).fold(Complex::ZERO, |total, column| {
                total.add(target[column].scale(system.observe.get(row, column)))
            });
            spectrum[harmonic] = response;
            if harmonic > 0 && harmonic < count - harmonic {
                spectrum[count - harmonic] = response.conjugate();
            }
        }
    }
    let outputs: Vec<Value> = output_spectra
        .iter()
        .map(|spectrum| build_floats_value(transform(spectrum, true).iter().map(|number| number.re).collect()))
        .collect();
    Ok(Value::List(outputs.into()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn solves_a_small_complex_system() {
        // [[2, 1], [1, 3]] x = [3, 5] -> x = [4/5, 7/5]
        let cells = [2.0, 1.0, 1.0, 3.0].map(|value| Complex::new(value, 0.0)).to_vec();
        let factored = FactoredMatrix::factor_matrix(2, cells).unwrap();
        let mut target = vec![Complex::new(3.0, 0.0), Complex::new(5.0, 0.0)];
        factored.solve_factored_system(&mut target);
        assert!((target[0].re - 0.8).abs() < 1e-12 && (target[1].re - 1.4).abs() < 1e-12);
    }
}
