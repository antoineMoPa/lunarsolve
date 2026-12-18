//! Simulates a linear circuit by modified nodal analysis: one equation per node (currents add up
//! to 0), and one per voltage source or inductor (the voltage across it).
//!
//! - From switch-on: everything starts at 0, then steps of the second order backward
//!   differentiation formula (BDF2). The matrix stays the same, so it is factored once.
//! - Steady state: the sources repeat with a period P. Each harmonic k/P is solved with complex
//!   impedances (jωC, jωL), then the harmonics add up again by an inverse FFT.

use std::f64::consts::TAU;

use num_integer::Integer;

use super::netlist::{Netlist, PartKind, Period, Probe, Wave};
use lunarsolve_kernels::numeric::NumericFunction;
use lunarsolve_vm::rational::Rational;
use lunarsolve_kernels::signal::fft::{transform, Complex};

/// A conductance from each node to the ground, so a node with only capacitors still has a voltage.
const LEAK_CONDUCTANCE: f64 = 1e-12;
pub const MAXIMUM_STEPS: usize = 400_000;
/// The longest period, in shortest periods of the sources, that steady state accepts.
const MAXIMUM_PERIOD_RATIO: f64 = 4096.0;

/// A square matrix factored as L*U with row swaps, to solve many right-hand sides.
pub struct Factored {
    size: usize,
    cells: Vec<Complex>,
    swaps: Vec<usize>,
}

impl Factored {
    pub fn factor(size: usize, mut cells: Vec<Complex>) -> Result<Factored, String> {
        let mut swaps = Vec::with_capacity(size);
        for column in 0..size {
            let pivot = (column..size)
                .max_by(|a, b| {
                    let size_of = |row: &usize| measure_size(cells[row * size + column]);
                    size_of(a).total_cmp(&size_of(b))
                })
                .unwrap_or(column);
            if measure_size(cells[pivot * size + column]) < 1e-300 {
                return Err("the circuit has no single solution: is a loop of voltage sources or inductors closed, or a source shorted?".to_string());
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
        Ok(Factored { size, cells, swaps })
    }

    pub fn solve(&self, target: &mut [Complex]) {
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

fn measure_size(number: Complex) -> f64 {
    number.re.abs() + number.im.abs()
}

/// Where each part's unknowns sit: node n is at n - 1, then one current per branch part.
struct Layout {
    node_count: usize,
    /// For each part, its current's position, for voltage sources and inductors.
    branches: Vec<Option<usize>>,
    size: usize,
}

impl Layout {
    fn build(netlist: &Netlist) -> Layout {
        let node_count = netlist.nodes.len() - 1;
        let mut next = node_count;
        let branches = netlist
            .parts
            .iter()
            .map(|part| {
                matches!(part.kind, PartKind::VoltageSource | PartKind::Inductor).then(|| {
                    next += 1;
                    next - 1
                })
            })
            .collect();
        Layout { node_count, branches, size: next }
    }
}

/// Builds the matrix: `capacitance` and `inductance` say what a capacitor and an inductor become
/// (a conductance, and the factor of the current in the voltage equation).
fn build_matrix(
    netlist: &Netlist,
    layout: &Layout,
    capacitance: impl Fn(f64) -> Complex,
    inductance: impl Fn(f64) -> Complex,
) -> Vec<Complex> {
    let size = layout.size;
    let mut cells = vec![Complex::ZERO; size * size];
    // Node 0 is the ground: it has no equation and no unknown.
    let node_position = |node: usize| (node > 0).then(|| node - 1);
    let mut stamp = |row: Option<usize>, column: Option<usize>, amount: Complex| {
        if let (Some(row), Some(column)) = (row, column) {
            let cell = &mut cells[row * size + column];
            *cell = cell.add(amount);
        }
    };
    for node in 0..layout.node_count {
        stamp(Some(node), Some(node), Complex::new(LEAK_CONDUCTANCE, 0.0));
    }
    for (part, branch) in netlist.parts.iter().zip(&layout.branches) {
        let (plus, minus) = (node_position(part.plus), node_position(part.minus));
        let mut stamp_admittance = |admittance: Complex| {
            stamp(plus, plus, admittance);
            stamp(minus, minus, admittance);
            stamp(plus, minus, admittance.negate());
            stamp(minus, plus, admittance.negate());
        };
        match part.kind {
            PartKind::Resistor => stamp_admittance(Complex::new(1.0 / part.value, 0.0)),
            PartKind::Capacitor => stamp_admittance(capacitance(part.value)),
            PartKind::CurrentSource => {}
            PartKind::VoltageSource | PartKind::Inductor => {
                let branch = *branch;
                stamp(plus, branch, Complex::ONE);
                stamp(minus, branch, Complex::ONE.negate());
                stamp(branch, plus, Complex::ONE);
                stamp(branch, minus, Complex::ONE.negate());
                if part.kind == PartKind::Inductor {
                    stamp(branch, branch, inductance(part.value).negate());
                }
            }
        }
    }
    cells
}

fn read_probe(solution: &[Complex], probe: &Probe) -> f64 {
    let voltage = |node: usize| if node == 0 { 0.0 } else { solution[node - 1].re };
    voltage(probe.plus) - voltage(probe.minus)
}

/// Every probe, at `count` times `step` apart from 0.
pub struct Run {
    pub step: f64,
    pub values: Vec<Vec<f64>>,
}

/// From switch-on: `count` samples `step` seconds apart, each made of `substeps` BDF2 steps.
pub fn simulate_switch_on(netlist: &Netlist, probes: &[Probe], step: f64, count: usize, substeps: usize) -> Result<Run, String> {
    let layout = Layout::build(netlist);
    let h = step / substeps as f64;
    let matrix = build_matrix(
        netlist,
        &layout,
        |farads| Complex::new(1.5 * farads / h, 0.0),
        |henries| Complex::new(1.5 * henries / h, 0.0),
    );
    let factored = Factored::factor(layout.size, matrix)?;
    let mut formulas: Vec<Option<NumericFunction>> =
        netlist.parts.iter().map(|part| part.wave.compile_formula()).collect::<Result<_, _>>()?;
    // The solutions one and two steps back. Everything starts at 0.
    let mut previous = vec![Complex::ZERO; layout.size];
    let mut before = vec![Complex::ZERO; layout.size];
    let mut values = vec![Vec::with_capacity(count); probes.len()];
    let across = |solution: &[Complex], plus: usize, minus: usize| {
        let voltage = |node: usize| if node == 0 { 0.0 } else { solution[node - 1].re };
        voltage(plus) - voltage(minus)
    };
    for (channel, _) in probes.iter().enumerate() {
        values[channel].push(0.0);
    }
    let mut target = vec![Complex::ZERO; layout.size];
    for index in 1..count {
        for substep in 1..=substeps {
            let time = ((index - 1) * substeps + substep) as f64 * h;
            target.iter_mut().for_each(|cell| *cell = Complex::ZERO);
            for ((part, branch), formula) in netlist.parts.iter().zip(&layout.branches).zip(formulas.iter_mut()) {
                let (plus, minus) = (part.plus.checked_sub(1), part.minus.checked_sub(1));
                let mut inject = |amount: f64| {
                    if let Some(plus) = plus {
                        target[plus].re += amount;
                    }
                    if let Some(minus) = minus {
                        target[minus].re -= amount;
                    }
                };
                match part.kind {
                    PartKind::Resistor => {}
                    PartKind::Capacitor => {
                        let history = part.value / h
                            * (2.0 * across(&previous, part.plus, part.minus) - 0.5 * across(&before, part.plus, part.minus));
                        inject(history);
                    }
                    PartKind::CurrentSource => inject(part.wave.read_value_at(time, formula)),
                    PartKind::VoltageSource => {
                        if let Some(branch) = branch {
                            target[*branch].re = part.wave.read_value_at(time, formula);
                        }
                    }
                    PartKind::Inductor => {
                        if let Some(branch) = branch {
                            target[*branch].re =
                                -part.value / h * (2.0 * previous[*branch].re - 0.5 * before[*branch].re);
                        }
                    }
                }
            }
            factored.solve(&mut target);
            std::mem::swap(&mut before, &mut previous);
            previous.copy_from_slice(&target);
        }
        for (channel, probe) in probes.iter().enumerate() {
            values[channel].push(read_probe(&previous, probe));
        }
    }
    Ok(Run { step, values })
}

/// The steady state over one period, `count` samples: a power of 2.
pub fn simulate_steady_period(netlist: &Netlist, probes: &[Probe], period: f64, count: usize) -> Result<Vec<Vec<f64>>, String> {
    let layout = Layout::build(netlist);
    // The spectrum of each source over one period.
    let mut spectra: Vec<Option<Vec<Complex>>> = Vec::new();
    for part in &netlist.parts {
        if !part.kind.is_source() {
            spectra.push(None);
            continue;
        }
        let mut formula = part.wave.compile_formula()?;
        let samples: Vec<Complex> = (0..count)
            .map(|index| Complex::new(part.wave.read_value_at(period * index as f64 / count as f64, &mut formula), 0.0))
            .collect();
        spectra.push(Some(transform(&samples, false)));
    }
    let mut probe_spectra = vec![vec![Complex::ZERO; count]; probes.len()];
    for harmonic in 0..=count / 2 {
        let omega = TAU * harmonic as f64 / period;
        let matrix = build_matrix(
            netlist,
            &layout,
            |farads| Complex::new(0.0, omega * farads),
            |henries| Complex::new(0.0, omega * henries),
        );
        let mut target = vec![Complex::ZERO; layout.size];
        let mut has_source = false;
        for ((part, branch), spectrum) in netlist.parts.iter().zip(&layout.branches).zip(&spectra) {
            let Some(spectrum) = spectrum else { continue };
            let amount = spectrum[harmonic];
            if measure_size(amount) < 1e-15 {
                continue;
            }
            has_source = true;
            match (part.kind, branch) {
                (PartKind::VoltageSource, Some(branch)) => target[*branch] = target[*branch].add(amount),
                _ => {
                    if let Some(plus) = part.plus.checked_sub(1) {
                        target[plus] = target[plus].add(amount);
                    }
                    if let Some(minus) = part.minus.checked_sub(1) {
                        target[minus] = target[minus].add(amount.negate());
                    }
                }
            }
        }
        if !has_source {
            continue;
        }
        Factored::factor(layout.size, matrix)?.solve(&mut target);
        for (channel, probe) in probes.iter().enumerate() {
            let voltage = |node: usize| if node == 0 { Complex::ZERO } else { target[node - 1] };
            let response = voltage(probe.plus).add(voltage(probe.minus).negate());
            probe_spectra[channel][harmonic] = response;
            if harmonic > 0 && harmonic < count - harmonic {
                probe_spectra[channel][count - harmonic] = response.conjugate();
            }
        }
    }
    Ok(probe_spectra
        .iter()
        .map(|spectrum| transform(spectrum, true).iter().map(|number| number.re).collect())
        .collect())
}

/// The time after which every periodic source repeats: exact when the frequencies are.
/// Err says why there is none.
pub fn find_common_period(netlist: &Netlist) -> Result<Option<Period>, String> {
    let mut periods: Vec<Period> = Vec::new();
    for part in netlist.parts.iter().filter(|part| part.kind.is_source()) {
        if part.wave.is_formula() {
            return Err(format!("{} follows a formula of t, which has no period. Use sine, square, triangle or samples", part.label));
        }
        if let Some(period) = part.wave.find_period() {
            periods.push(period);
        }
    }
    let Some(first) = periods.first().cloned() else { return Ok(None) };
    let shortest = periods.iter().map(|period| period.seconds).fold(f64::INFINITY, f64::min);
    let common = if periods.iter().all(|period| period.exact.is_some()) {
        let mut common = first.exact.clone().unwrap_or(Rational::ONE);
        for period in &periods[1..] {
            common = find_rational_multiple(&common, period.exact.as_ref().unwrap_or(&Rational::ONE));
        }
        Period { seconds: common.to_float(), exact: Some(common) }
    } else {
        let mut common = first.seconds;
        for period in &periods[1..] {
            common = find_float_multiple(common, period.seconds)
                .ok_or("the sources repeat at periods with no common multiple")?;
        }
        Period { exact: None, seconds: common }
    };
    if common.seconds / shortest > MAXIMUM_PERIOD_RATIO {
        return Err("the sources only repeat together after a very long time".to_string());
    }
    Ok(Some(common))
}

/// The least common multiple of two fractions: lcm of numerators over gcd of denominators.
fn find_rational_multiple(a: &Rational, b: &Rational) -> Rational {
    let parts = |number: &Rational| (number.get_numerator().to_big_integer(), number.get_denominator().to_big_integer());
    match (parts(a), parts(b)) {
        ((Some(a_top), Some(a_bottom)), (Some(b_top), Some(b_bottom))) => {
            let top = Rational::from_big_integer(a_top.lcm(&b_top));
            let bottom = Rational::from_big_integer(a_bottom.gcd(&b_bottom));
            top.divide_number(&bottom).unwrap_or_else(|_| a.clone())
        }
        _ => a.clone(),
    }
}

/// a*m == b*n for small m, n, within a millionth.
fn find_float_multiple(a: f64, b: f64) -> Option<f64> {
    for m in 1..=64u32 {
        let candidate = a * m as f64;
        let n = (candidate / b).round();
        if n >= 1.0 && (candidate - n * b).abs() <= 1e-6 * candidate {
            return Some(candidate);
        }
    }
    None
}

/// The shortest time a source changes over, for the step size: a period, a sample.
pub fn find_shortest_detail(netlist: &Netlist) -> Option<f64> {
    netlist
        .parts
        .iter()
        .filter_map(|part| match &part.wave {
            Wave::Samples { rate, .. } => Some(1.0 / rate.hertz),
            wave => wave.find_period().map(|period| period.seconds),
        })
        .reduce(f64::min)
}

/// A rough time for the circuit to settle: the slowest R*C and L/R, from the largest and smallest parts.
pub fn estimate_settling_time(netlist: &Netlist) -> f64 {
    let largest = |kind: PartKind| netlist.parts.iter().filter(|part| part.kind == kind).map(|part| part.value).reduce(f64::max);
    let smallest = |kind: PartKind| netlist.parts.iter().filter(|part| part.kind == kind).map(|part| part.value).reduce(f64::min);
    let resistance_total: f64 = netlist.parts.iter().filter(|part| part.kind == PartKind::Resistor).map(|part| part.value).sum();
    let mut slowest: f64 = 0.0;
    if let Some(capacitance) = largest(PartKind::Capacitor) {
        slowest = slowest.max(capacitance * resistance_total.max(1.0));
    }
    if let Some(inductance) = largest(PartKind::Inductor) {
        slowest = slowest.max(inductance / smallest(PartKind::Resistor).unwrap_or(1.0).max(1e-3));
        if let Some(capacitance) = largest(PartKind::Capacitor) {
            slowest = slowest.max(TAU * (inductance * capacitance).sqrt());
        }
    }
    if slowest > 0.0 { 5.0 * slowest } else { 1e-3 }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_the_least_common_multiple_of_periods() {
        let a = Rational::parse_literal("1/1000").unwrap();
        let b = Rational::parse_literal("1/1500").unwrap();
        assert_eq!(find_rational_multiple(&a, &b), Rational::parse_literal("1/500").unwrap());
    }

    #[test]
    fn solves_a_small_complex_system() {
        // [[2, 1], [1, 3]] x = [3, 5] -> x = [4/5, 7/5]
        let cells = [2.0, 1.0, 1.0, 3.0].map(|value| Complex::new(value, 0.0)).to_vec();
        let factored = Factored::factor(2, cells).unwrap();
        let mut target = vec![Complex::new(3.0, 0.0), Complex::new(5.0, 0.0)];
        factored.solve(&mut target);
        assert!((target[0].re - 0.8).abs() < 1e-12 && (target[1].re - 1.4).abs() < 1e-12);
    }
}
