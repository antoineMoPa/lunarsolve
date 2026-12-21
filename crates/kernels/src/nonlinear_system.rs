//! Systems that change with time and bend: G·x + C·x' + N(x) = B·u(t). N(x) is a sum of branches,
//! each a flow between two unknowns set by the difference of two unknowns. Nothing here knows a
//! domain: lisp writes the formula of each flow, and searches for steady states with these runs.
//!
//!   (step-nonlinear-system G C B inputs h count substeps O branches)
//!       like step-linear-system, with Newton's method at each step: from x = 0, one floats per row of O.
//!   (step-nonlinear-system G C B inputs h count substeps O branches start guess)
//!       from x = start: (outputs end slopes). The slopes tell how the end moves with the start, one
//!       floats per unknown of the end. guess: a solution nearby. nothing when a step has no solution.
//!   Both take options last, as step-linear-system does (system_options.rs): a start, and switches.
//!
//! A branch is (from to plus minus flow slope knee width). With v = x[plus] - x[minus], the formula
//! flow of v goes out of `from` and into `to`; slope is its derivative. Unknowns count from 0, and -1
//! is a fixed zero. Above the knee the flow multiplies by e every width, so Newton climbs slowly
//! there; both are nothing for a gentle flow.

use std::rc::Rc;

use crate::floats::{build_floats_value, read_floats};
use crate::linear_system::{
    read_count, read_list_items, read_positive_number, read_system, FactoredMatrix, System, MAXIMUM_STEPS,
};
use crate::numeric::NumericFunction;
use crate::signal::fft::Complex;
use crate::system_options::{read_run_options, Switches};
use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

pub static NATIVES: [NativeFunction; 1] =
    [NativeFunction { name: "step-nonlinear-system", call: step_nonlinear_system }];

const NEWTON_ITERATIONS: usize = 80;
/// Newton averages its steps from this iteration on, in case it jumps back and forth.
const DAMPED_ITERATION: usize = 30;
/// The most steps that follow a sudden change, when Newton alone fails.
const FOLLOWING_STEPS: usize = 400;

struct Branch {
    from: Option<usize>,
    to: Option<usize>,
    plus: Option<usize>,
    minus: Option<usize>,
    flow: NumericFunction,
    slope: NumericFunction,
    /// Where the flow gets steep, and over which width it multiplies by e.
    knee: Option<(f64, f64)>,
}

impl Branch {
    fn read_control(&self, x: &[f64]) -> f64 {
        let read = |unknown: Option<usize>| unknown.map_or(0.0, |index| x[index]);
        read(self.plus) - read(self.minus)
    }

    /// Shortens a Newton step up a steep flow, which would overflow. `old` is the last v.
    fn limit_control(&self, new: f64, old: f64) -> f64 {
        let Some((knee, width)) = self.knee else { return new };
        let base = old.max(knee);
        if new - base > 2.0 * width { base + width * ((new - base) / width).ln_1p() } else { new }
    }
}

fn read_branch(value: &Value, size: usize) -> Option<Branch> {
    let items = read_list_items(value)?;
    let [from, to, plus, minus, flow, slope, knee, width] = &items[..] else { return None };
    let read_number = |value: &Value| match value {
        Value::Number(number) => Some(number.to_float()),
        _ => None,
    };
    let read_unknown = |value: &Value| {
        let index = read_number(value)?;
        (index.fract() == 0.0 && index >= -1.0 && index < size as f64).then_some((index >= 0.0).then_some(index as usize))
    };
    let compile = |formula: &Value| NumericFunction::compile_formula(formula, &[Rc::from("v")]).ok();
    Some(Branch {
        from: read_unknown(from)?,
        to: read_unknown(to)?,
        plus: read_unknown(plus)?,
        minus: read_unknown(minus)?,
        flow: compile(flow)?,
        slope: compile(slope)?,
        knee: read_number(knee).zip(read_number(width).filter(|width| *width > 0.0)),
    })
}

/// Solves A·x + N(x) = target. On success x moves from the guess to the solution, and the result is
/// the slopes A + N'(x), factored.
fn run_newton(base: &[f64], branches: &mut [Branch], target: &[f64], x: &mut [f64]) -> Option<FactoredMatrix> {
    let size = x.len();
    let mut controls: Vec<f64> =
        branches.iter().map(|branch| branch.limit_control(branch.read_control(x), f64::NEG_INFINITY)).collect();
    for iteration in 0..NEWTON_ITERATIONS {
        let mut cells: Vec<Complex> = base.iter().map(|cell| Complex::new(*cell, 0.0)).collect();
        let mut next: Vec<Complex> = target.iter().map(|value| Complex::new(*value, 0.0)).collect();
        // Each branch becomes its tangent at v: flow + slope·(v' - v).
        for (branch, v) in branches.iter_mut().zip(&controls) {
            let (flow, slope) = (branch.flow.evaluate_at(&[*v]), branch.slope.evaluate_at(&[*v]));
            for (end, sign) in [(branch.from, 1.0), (branch.to, -1.0)] {
                let Some(row) = end else { continue };
                next[row].re -= sign * (flow - slope * v);
                for (column, side) in [(branch.plus, sign), (branch.minus, -sign)] {
                    if let Some(column) = column {
                        cells[row * size + column].re += side * slope;
                    }
                }
            }
        }
        let factors = FactoredMatrix::factor_matrix(size, cells).ok()?;
        factors.solve_factored_system(&mut next);
        let solution: Vec<f64> = next.iter().map(|value| value.re).collect();
        if solution.iter().any(|value| !value.is_finite()) {
            return None;
        }
        let mut is_done = true;
        for (branch, v) in branches.iter().zip(&mut controls) {
            let wanted = branch.read_control(&solution);
            is_done &= (wanted - *v).abs() <= 1e-7 * (1.0 + wanted.abs());
            let limited = branch.limit_control(wanted, *v);
            *v = if iteration < DAMPED_ITERATION { limited } else { 0.5 * (limited + *v) };
        }
        if is_done {
            x.copy_from_slice(&solution);
            return Some(factors);
        }
    }
    None
}

/// When Newton fails, the solution is far: the system flips. Holds the unknowns that branches touch
/// near their last values, and loosens that hold until nothing holds them.
fn follow_sudden_change(base: &[f64], branches: &mut [Branch], target: &[f64], x: &mut [f64]) -> Option<FactoredMatrix> {
    let size = x.len();
    let is_held: Vec<bool> =
        (0..size).map(|row| branches.iter().any(|branch| branch.from == Some(row) || branch.to == Some(row))).collect();
    let mut reached = x.to_vec();
    let mut hold = 1.0;
    for _ in 0..FOLLOWING_STEPS {
        let mut held_base = base.to_vec();
        let mut held_target = target.to_vec();
        for row in (0..size).filter(|row| is_held[*row]) {
            held_base[row * size + row] += hold;
            held_target[row] += hold * reached[row];
        }
        hold *= if run_newton(&held_base, branches, &held_target, &mut reached).is_some() { 0.5 } else { 10.0 };
        if hold < 1e-6 {
            if let Some(factors) = run_newton(base, branches, target, &mut reached) {
                x.copy_from_slice(&reached);
                return Some(factors);
            }
        }
    }
    None
}

struct Run {
    /// O·x at the start, then every `substeps` steps. One per row of O.
    outputs: Vec<Vec<f64>>,
    end: Vec<f64>,
    /// How the end moves with each unknown of the start: one column each.
    slopes: Vec<Vec<f64>>,
}

/// Takes the steps. The first knows one past value, so it is backward Euler; the others are BDF2.
/// The error is the step that has no solution.
#[allow(clippy::too_many_arguments)]
fn run_steps(
    system: &System, branches: &mut [Branch], h: f64, total: usize, substeps: usize,
    start: &[f64], guess: &[f64], wants_slopes: bool, switches: &Switches,
) -> Result<Run, usize> {
    let size = system.g.rows;
    let build_base = |weight: f64| -> Vec<f64> {
        system.g.cells.iter().zip(&system.c.cells).map(|(g, c)| g + weight / h * c).collect()
    };
    let (euler, bdf2) = (build_base(1.0), build_base(1.5));
    // What the last two values carry into a step: C·(the past).
    let push_past = |is_first: bool, now: &[f64], old: &[f64]| {
        let (a, b) = if is_first { (1.0, 0.0) } else { (2.0, -0.5) };
        let past: Vec<f64> = now.iter().zip(old).map(|(now, old)| (a * now + b * old) / h).collect();
        let mut pushed = vec![0.0; size];
        system.c.multiply_into(&past, &mut pushed);
        pushed
    };
    let observe = |x: &[f64]| {
        let mut observed = vec![0.0; system.observe.rows];
        system.observe.multiply_into(x, &mut observed);
        observed
    };
    let mut outputs: Vec<Vec<f64>> = observe(start).into_iter().map(|value| vec![value]).collect();
    let (mut previous, mut before) = (start.to_vec(), start.to_vec());
    let mut now = guess.to_vec();
    let mut slopes: Vec<Vec<f64>> = (0..if wants_slopes { size } else { 0 })
        .map(|column| (0..size).map(|row| if row == column { 1.0 } else { 0.0 }).collect())
        .collect();
    let mut old_slopes = slopes.clone();
    for index in 0..total {
        let is_first = index == 0;
        let unswitched = if is_first { &euler } else { &bdf2 };
        let switched;
        let base = if switches.is_empty() {
            unswitched
        } else {
            switched = switches.add_to_base(unswitched, index);
            &switched
        };
        let mut target = push_past(is_first, &previous, &before);
        for (row, slot) in target.iter_mut().enumerate() {
            *slot += system.inputs.iter().enumerate().map(|(input, values)| system.b.get(row, input) * values[index]).sum::<f64>();
        }
        let factors = run_newton(base, branches, &target, &mut now)
            .or_else(|| follow_sudden_change(base, branches, &target, &mut now))
            .ok_or(index + 1)?;
        before = std::mem::replace(&mut previous, now.clone());
        for (current, old) in slopes.iter_mut().zip(&mut old_slopes) {
            let mut moved: Vec<Complex> =
                push_past(is_first, current, old).iter().map(|value| Complex::new(*value, 0.0)).collect();
            factors.solve_factored_system(&mut moved);
            *old = std::mem::replace(current, moved.iter().map(|value| value.re).collect());
        }
        if (index + 1) % substeps == 0 {
            outputs.iter_mut().zip(observe(&now)).for_each(|(output, value)| output.push(value));
        }
    }
    Ok(Run { outputs, end: previous, slopes })
}

fn build_floats_list(rows: impl IntoIterator<Item = Vec<f64>>) -> Value {
    Value::List(rows.into_iter().map(build_floats_value).collect::<Vec<_>>().into())
}

fn step_nonlinear_system(arguments: &[Value]) -> Result<Value, String> {
    let name = "step-nonlinear-system";
    let [g, c, b, inputs, step, count, substeps, observe, branches, from @ ..] = arguments else {
        return Err(format!("{name}: expects G, C, B, inputs, a step, a count, substeps, O and branches"));
    };
    let system = read_system(name, g, c, b, inputs, observe)?;
    let size = system.g.rows;
    let mut branches: Vec<Branch> = read_list_items(branches)
        .ok_or_else(|| format!("{name}: the branches are a list, got {branches}"))?
        .iter()
        .map(|item| read_branch(item, size).ok_or_else(|| format!("{name}: cannot read the branch {item}")))
        .collect::<Result<_, _>>()?;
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
    let (positional, options) = match from {
        [] => (None, None),
        [options] => (None, Some(options)),
        [start, guess] => (Some((start, guess)), None),
        [start, guess, options] => (Some((start, guess)), Some(options)),
        _ => return Err(format!("{name}: expects a start and a guess after the branches, then options")),
    };
    let options = read_run_options(options, name, size, total)?;
    match positional {
        None => {
            let start = options.start.as_deref().map_or_else(|| vec![0.0; size], <[f64]>::to_vec);
            let run = run_steps(&system, &mut branches, h, total, substeps, &start, &start, false, &options.switches)
                .map_err(|index| format!("the system has no solution near {:.3e}", index as f64 * h))?;
            Ok(build_floats_list(run.outputs))
        }
        Some((start, guess)) => {
            let (start, guess) = (read_floats(start)?, read_floats(guess)?);
            if start.len() != size || guess.len() != size {
                return Err(format!("{name}: the start and the guess need {size} numbers"));
            }
            let Ok(run) = run_steps(&system, &mut branches, h, total, substeps, &start, &guess, true, &options.switches) else {
                return Ok(Value::Nothing);
            };
            let rows = (0..size).map(|row| run.slopes.iter().map(|column| column[row]).collect());
            Ok(Value::List(vec![build_floats_list(run.outputs), build_floats_value(run.end), build_floats_list(rows)].into()))
        }
    }
}
