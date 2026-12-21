//! The options of step-linear-system and step-nonlinear-system: where a run starts, and parts of G
//! that switch on and off with time. Nothing here knows a domain either.
//!
//!   options: a list of (name value) pairs, or nothing.
//!     (start x)            the unknowns at time 0, floats. 0 by default.
//!     (switches ((D s) ...))   G becomes G + Σ s_k(t)·D_k. D_k is a matrix like G; s_k holds one value
//!                          per step, like an input. The matrix is factored again only when an s_k
//!                          changes, and each combination of values once.

use std::collections::HashMap;
use std::rc::Rc;

use crate::floats::read_floats;
use crate::linear_system::{read_list_items, read_matrix, FactoredMatrix, Matrix};
use crate::signal::fft::Complex;
use lunarsolve_vm::value::Value;

pub(crate) struct Switches {
    matrices: Vec<Matrix>,
    values: Vec<Rc<[f64]>>,
}

pub(crate) struct RunOptions {
    pub start: Option<Rc<[f64]>>,
    pub switches: Switches,
}

impl Switches {
    pub fn is_empty(&self) -> bool {
        self.matrices.is_empty()
    }

    /// The values of the switches at a step: the key of a factored matrix.
    pub fn read_state(&self, index: usize) -> Vec<u64> {
        self.values.iter().map(|values| values[index].to_bits()).collect()
    }

    /// base + Σ s_k·D_k, for the values of the switches at a step.
    pub fn add_to_base(&self, base: &[f64], index: usize) -> Vec<f64> {
        let mut cells = base.to_vec();
        for (matrix, values) in self.matrices.iter().zip(&self.values) {
            let value = values[index];
            if value == 0.0 {
                continue;
            }
            cells.iter_mut().zip(&matrix.cells).for_each(|(cell, change)| *cell += value * change);
        }
        cells
    }
}

/// Factored matrices of base + switches, one per combination of switch values met so far.
pub(crate) struct SwitchedFactors<'a> {
    base: Vec<f64>,
    switches: &'a Switches,
    known: HashMap<Vec<u64>, Rc<FactoredMatrix>>,
}

impl<'a> SwitchedFactors<'a> {
    pub fn new(base: Vec<f64>, switches: &'a Switches) -> SwitchedFactors<'a> {
        SwitchedFactors { base, switches, known: HashMap::new() }
    }

    pub fn find_factors(&mut self, index: usize) -> Result<Rc<FactoredMatrix>, String> {
        let state = self.switches.read_state(index);
        if let Some(factors) = self.known.get(&state) {
            return Ok(factors.clone());
        }
        let size = (self.base.len() as f64).sqrt() as usize;
        let cells = self.switches.add_to_base(&self.base, index).into_iter().map(|cell| Complex::new(cell, 0.0)).collect();
        let factors = Rc::new(FactoredMatrix::factor_matrix(size, cells)?);
        self.known.insert(state, factors.clone());
        Ok(factors)
    }
}

/// Reads the options after the usual arguments. `steps`: how many values each switch needs.
pub(crate) fn read_run_options(value: Option<&Value>, name: &str, size: usize, steps: usize) -> Result<RunOptions, String> {
    let mut options = RunOptions { start: None, switches: Switches { matrices: vec![], values: vec![] } };
    let Some(value) = value else { return Ok(options) };
    if matches!(value, Value::Nothing) {
        return Ok(options);
    }
    let pairs = read_list_items(value).ok_or_else(|| format!("{name}: the options are a list of (name value), got {value}"))?;
    for pair in pairs {
        let items = read_list_items(&pair).unwrap_or_default();
        match &items[..] {
            [Value::Symbol(key), start] if &**key == "start" => {
                let start = read_floats(start).map_err(|error| format!("{name}: the start: {error}"))?;
                if start.len() != size {
                    return Err(format!("{name}: the start needs {size} numbers, got {}", start.len()));
                }
                options.start = Some(start);
            }
            [Value::Symbol(key), switches] if &**key == "switches" => {
                let switches = read_list_items(switches).ok_or_else(|| format!("{name}: the switches are a list"))?;
                for switch in switches {
                    let [matrix, values] = &read_list_items(&switch).unwrap_or_default()[..] else {
                        return Err(format!("{name}: a switch is (D values), got {switch}"));
                    };
                    let matrix = read_matrix(matrix, name, "a switch")?;
                    if matrix.rows != size || matrix.columns != size {
                        return Err(format!("{name}: a switch needs a {size}x{size} matrix"));
                    }
                    let values = read_floats(values).map_err(|error| format!("{name}: a switch: {error}"))?;
                    if values.len() < steps {
                        return Err(format!("{name}: a switch has {} values for {steps} steps", values.len()));
                    }
                    options.switches.matrices.push(matrix);
                    options.switches.values.push(values);
                }
            }
            _ => return Err(format!("{name}: unknown option {pair}: expects (start x) or (switches ...)")),
        }
    }
    Ok(options)
}
