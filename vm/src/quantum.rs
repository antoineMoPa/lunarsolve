//! The numeric side of lib/quantum.lisp: sampling measurements, and describing the pictures of
//! `bloch`, `show_state` and `circuit` for the page (webui/src/quantum/).
//!
//! The lisp side keeps amplitudes exact. Here they become floating point numbers, once.

use std::f64::consts::TAU;
use std::rc::Rc;
use std::sync::atomic::{AtomicU64, Ordering};

use serde_json::{json, Value as Json};

use crate::numeric::NumericFunction;
use crate::rational::Rational;
use crate::value::Value;

/// How many pictures an animated state gets, over t from 0 to 2*pi.
const ANIMATION_FRAMES: usize = 120;

/// (quantum-sample probabilities shots) -> (count ...), one count per basis state.
pub fn sample_measurements(probabilities: &Value, shots: &Value) -> Result<Value, String> {
    let weights: Vec<f64> = read_list(probabilities)?
        .iter()
        .map(|formula| evaluate_constant(formula, "measure"))
        .collect::<Result<_, _>>()?;
    let shots = match shots {
        Value::Number(number) => number.to_index().ok_or("measure expects a whole number of shots")?,
        _ => return Err("measure expects a whole number of shots".to_string()),
    };
    let total: f64 = weights.iter().sum();
    if !(total > 0.0) || weights.iter().any(|weight| *weight < 0.0 || !weight.is_finite()) {
        return Err("measure needs a state with a length above 0".to_string());
    }
    let mut cumulative = Vec::with_capacity(weights.len());
    let mut running = 0.0;
    for weight in &weights {
        running += weight / total;
        cumulative.push(running);
    }
    let mut counts = vec![0usize; weights.len()];
    let mut random = RandomNumbers::start_new();
    for _ in 0..shots {
        let draw = random.next_unit();
        let index = cumulative
            .iter()
            .position(|limit| draw < *limit)
            .unwrap_or_else(|| last_nonzero_index(&weights));
        counts[index] += 1;
    }
    let items = counts
        .into_iter()
        .map(|count| Value::Number(Rational::from_count(count)))
        .collect::<Vec<_>>();
    Ok(Value::List(items.into()))
}

fn last_nonzero_index(weights: &[f64]) -> usize {
    weights.iter().rposition(|weight| *weight > 0.0).unwrap_or(0)
}

/// splitmix64. Each call of `measure` takes a new seed. Native builds mix in the clock;
/// the browser build has no clock here, so it repeats from one page load to the next.
struct RandomNumbers {
    state: u64,
}

static NEXT_SEED: AtomicU64 = AtomicU64::new(0);

impl RandomNumbers {
    fn start_new() -> Self {
        let count = NEXT_SEED.fetch_add(0x9E37_79B9_7F4A_7C15, Ordering::Relaxed);
        RandomNumbers { state: count ^ read_clock_seed() }
    }

    fn next_unit(&mut self) -> f64 {
        self.state = self.state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut mixed = self.state;
        mixed = (mixed ^ (mixed >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        mixed = (mixed ^ (mixed >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        mixed ^= mixed >> 31;
        (mixed >> 11) as f64 / (1u64 << 53) as f64
    }
}

#[cfg(not(target_arch = "wasm32"))]
fn read_clock_seed() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos() as u64)
}

#[cfg(target_arch = "wasm32")]
fn read_clock_seed() -> u64 {
    0x2545_F491_4F6C_DD1D
}

/// One amplitude as numbers.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Amplitude {
    pub real: f64,
    pub imaginary: f64,
}

impl Amplitude {
    fn get_size_squared(self) -> f64 {
        self.real * self.real + self.imaginary * self.imaginary
    }
}

/// A quantum picture: (quantum view qubit-count steps states).
#[derive(Debug, Clone, PartialEq)]
pub struct QuantumPicture {
    pub view: String,
    pub qubit_count: usize,
    /// (label, qubits from 1, how many of the qubits are controls)
    pub steps: Vec<(String, Vec<usize>, usize)>,
    /// One state per step of a circuit (the start first), or one per frame of an animation.
    pub states: Vec<Vec<Amplitude>>,
    pub is_animated: bool,
}

impl QuantumPicture {
    pub fn read_value(value: &Value) -> Result<QuantumPicture, String> {
        let items = read_list(value)?;
        let [_, Value::Symbol(view), qubit_count, steps, states] = &items[..] else {
            return Err(format!("unknown output {value}"));
        };
        let qubit_count = match qubit_count {
            Value::Number(number) => number.to_index().ok_or("a quantum picture needs a count of qubits")?,
            _ => return Err("a quantum picture needs a count of qubits".to_string()),
        };
        let steps = read_list(steps)?
            .iter()
            .map(read_step)
            .collect::<Result<Vec<_>, _>>()?;
        let exact_states: Vec<Vec<(Value, Value)>> = read_list(states)?
            .iter()
            .map(|state| read_list(state)?.iter().map(read_parts).collect())
            .collect::<Result<_, String>>()?;
        let is_animated = &**view != "circuit"
            && exact_states.iter().flatten().any(|(real, imaginary)| {
                contains_time(real) || contains_time(imaginary)
            });
        let states = if is_animated {
            let state = exact_states.first().ok_or("a quantum picture needs a state")?;
            sample_frames(state)?
        } else {
            exact_states
                .iter()
                .map(|state| evaluate_state(state, 0.0))
                .collect::<Result<_, _>>()?
        };
        Ok(QuantumPicture {
            view: view.to_string(),
            qubit_count,
            steps,
            states,
            is_animated,
        })
    }

    /// What webui/src/quantum/quantum_view.ts reads.
    pub fn describe_as_json(&self) -> Json {
        let states: Vec<Json> = self
            .states
            .iter()
            .map(|state| {
                json!({
                    "amplitudes": state.iter().map(|a| [round_for_page(a.real), round_for_page(a.imaginary)]).collect::<Vec<_>>(),
                    "bloch": (1..=self.qubit_count)
                        .map(|qubit| find_bloch_vector(state, self.qubit_count, qubit).map(round_for_page))
                        .collect::<Vec<_>>(),
                })
            })
            .collect();
        let steps: Vec<Json> = self
            .steps
            .iter()
            .map(|(label, qubits, controls)| json!({ "label": label, "qubits": qubits, "controls": controls }))
            .collect();
        let mut description = json!({
            "kind": "quantum", "view": self.view, "qubits": self.qubit_count,
            "steps": steps, "states": states,
        });
        if self.is_animated {
            description["time"] = json!([0.0, TAU]);
        }
        description
    }

    /// For the terminal: the probabilities, or the Bloch vectors, of the last state.
    pub fn describe_as_text(&self) -> String {
        let state = if self.is_animated { self.states.first() } else { self.states.last() };
        let Some(state) = state else {
            return "quantum".to_string();
        };
        let mut lines = Vec::new();
        if self.view == "circuit" {
            let steps: Vec<String> = self
                .steps
                .iter()
                .map(|(label, qubits, controls)| {
                    let qubits: Vec<String> = qubits.iter().map(usize::to_string).collect();
                    let control_mark = if *controls > 0 { "controlled " } else { "" };
                    format!("{control_mark}{label} on {}", qubits.join(","))
                })
                .collect();
            lines.push(format!("circuit of {} qubits: {}", self.qubit_count, steps.join(", ")));
        }
        if self.view == "bloch" {
            for qubit in 1..=self.qubit_count {
                let [x, y, z] = find_bloch_vector(state, self.qubit_count, qubit);
                lines.push(format!("qubit {qubit}: x = {x:.3}, y = {y:.3}, z = {z:.3}"));
            }
        } else {
            let total: f64 = state.iter().map(|a| a.get_size_squared()).sum();
            for (index, amplitude) in state.iter().enumerate() {
                let chance = amplitude.get_size_squared() / total.max(f64::MIN_POSITIVE);
                if chance > 1e-12 {
                    let bits = write_bits(index, self.qubit_count);
                    lines.push(format!("|{bits}>  {:.1}%", chance * 100.0));
                }
            }
        }
        if self.is_animated {
            lines.push("(animated with t: open it in lunarsolve --web)".to_string());
        }
        lines.join("\n")
    }
}

/// The direction of one qubit, from the state of all of them: x, y, z of its reduced density
/// matrix. Length 1 for a qubit on its own, shorter when it is entangled.
pub fn find_bloch_vector(state: &[Amplitude], qubit_count: usize, qubit: usize) -> [f64; 3] {
    let weight = 1usize << (qubit_count - qubit);
    let (mut zero, mut one, mut real, mut imaginary) = (0.0, 0.0, 0.0, 0.0);
    for (index, amplitude) in state.iter().enumerate() {
        if index & weight != 0 {
            one += amplitude.get_size_squared();
            continue;
        }
        zero += amplitude.get_size_squared();
        let partner = state[index | weight];
        // a * conj(b)
        real += amplitude.real * partner.real + amplitude.imaginary * partner.imaginary;
        imaginary += amplitude.imaginary * partner.real - amplitude.real * partner.imaginary;
    }
    let total = zero + one;
    if !(total > 0.0) {
        return [0.0, 0.0, 0.0];
    }
    [2.0 * real / total, -2.0 * imaginary / total, (zero - one) / total]
}

fn write_bits(index: usize, qubit_count: usize) -> String {
    (0..qubit_count)
        .rev()
        .map(|shift| if index >> shift & 1 == 1 { '1' } else { '0' })
        .collect()
}

/// Rounds tiny float noise away: 6.1e-17 becomes 0.
fn round_for_page(number: f64) -> f64 {
    (number * 1e9).round() / 1e9
}

fn read_step(step: &Value) -> Result<(String, Vec<usize>, usize), String> {
    let items = read_list(step)?;
    let [Value::Text(label), qubits, Value::Number(controls)] = &items[..] else {
        return Err(format!("unknown circuit step {step}"));
    };
    let qubits = read_list(qubits)?
        .iter()
        .map(|qubit| match qubit {
            Value::Number(number) => number.to_index().ok_or_else(|| format!("unknown qubit {qubit}")),
            _ => Err(format!("unknown qubit {qubit}")),
        })
        .collect::<Result<_, _>>()?;
    Ok((label.iter().collect(), qubits, controls.to_index().unwrap_or(0)))
}

fn read_parts(parts: &Value) -> Result<(Value, Value), String> {
    match &read_list(parts)?[..] {
        [real, imaginary] => Ok((real.clone(), imaginary.clone())),
        _ => Err(format!("unknown amplitude {parts}")),
    }
}

fn sample_frames(state: &[(Value, Value)]) -> Result<Vec<Vec<Amplitude>>, String> {
    let mut functions: Vec<(NumericFunction, NumericFunction)> = state
        .iter()
        .map(|(real, imaginary)| Ok((compile_amplitude_part(real)?, compile_amplitude_part(imaginary)?)))
        .collect::<Result<_, String>>()?;
    Ok((0..ANIMATION_FRAMES)
        .map(|frame| {
            let time = TAU * frame as f64 / ANIMATION_FRAMES as f64;
            functions
                .iter_mut()
                .map(|(real, imaginary)| {
                    real.set_time(time);
                    imaginary.set_time(time);
                    Amplitude { real: real.evaluate_at(&[]), imaginary: imaginary.evaluate_at(&[]) }
                })
                .collect()
        })
        .collect())
}

fn evaluate_state(state: &[(Value, Value)], time: f64) -> Result<Vec<Amplitude>, String> {
    state
        .iter()
        .map(|(real, imaginary)| {
            let evaluate = |part: &Value| -> Result<f64, String> {
                let mut function = compile_amplitude_part(part)?;
                function.set_time(time);
                Ok(function.evaluate_at(&[]))
            };
            Ok(Amplitude { real: evaluate(real)?, imaginary: evaluate(imaginary)? })
        })
        .collect()
}

fn compile_amplitude_part(formula: &Value) -> Result<NumericFunction, String> {
    let no_names: [Rc<str>; 0] = [];
    NumericFunction::compile_formula(formula, &no_names)
        .map_err(|_| format!("the amplitudes need numbers, got {formula}. Give its unknowns a value"))
}

fn evaluate_constant(formula: &Value, name: &str) -> Result<f64, String> {
    if contains_time(formula) {
        return Err(format!("{name} needs numbers, got {formula}"));
    }
    let number = compile_amplitude_part(formula)?.evaluate_at(&[]);
    if number.is_finite() { Ok(number) } else { Err(format!("{name} needs numbers, got {formula}")) }
}

fn contains_time(formula: &Value) -> bool {
    match formula {
        Value::Symbol(name) => &**name == "t",
        Value::List(items) => items.copy_to_vec().iter().any(contains_time),
        _ => false,
    }
}

fn read_list(value: &Value) -> Result<Vec<Value>, String> {
    match value {
        Value::List(items) => Ok(items.copy_to_vec()),
        _ => Err(format!("expected a list, got {value}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn amplitude(real: f64, imaginary: f64) -> Amplitude {
        Amplitude { real, imaginary }
    }

    #[test]
    fn finds_bloch_vectors_of_basis_and_bell_states() {
        let half = std::f64::consts::FRAC_1_SQRT_2;
        assert_eq!(find_bloch_vector(&[amplitude(1.0, 0.0), amplitude(0.0, 0.0)], 1, 1), [0.0, 0.0, 1.0]);
        let plus_i = [amplitude(half, 0.0), amplitude(0.0, half)];
        let [x, y, z] = find_bloch_vector(&plus_i, 1, 1);
        assert!(x.abs() < 1e-12 && (y - 1.0).abs() < 1e-12 && z.abs() < 1e-12);
        let bell = [amplitude(half, 0.0), amplitude(0.0, 0.0), amplitude(0.0, 0.0), amplitude(half, 0.0)];
        for qubit in 1..=2 {
            let vector = find_bloch_vector(&bell, 2, qubit);
            assert!(vector.iter().all(|part| part.abs() < 1e-12));
        }
    }

    #[test]
    fn writes_bits_with_qubit_1_on_the_left() {
        assert_eq!(write_bits(1, 3), "001");
        assert_eq!(write_bits(4, 3), "100");
    }
}
