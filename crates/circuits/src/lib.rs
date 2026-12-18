//! Electric circuits and digital modulation, for lib/circuits.lisp and lib/modulation.lisp.
//!
//! - netlist.rs reads parts, probes and waves.
//! - simulation.rs solves the circuit: from switch-on, and in its steady state.
//! - scope.rs describes what the page shows: schematics, scopes, constellations.
//! - modulation.rs makes and reads modulated waves.
//!
//! Lisp calls (circuit-function 'name arguments...).

pub mod modulation;
pub mod netlist;
pub mod scope;
pub mod simulation;

use netlist::{evaluate_number, Netlist};
use simulation::simulate_switch_on;

use lunarsolve_kernels::signal::values::build_vector;
use lunarsolve_vm::native::NativeFunction;
use lunarsolve_vm::value::Value;

/// (circuit-function 'name arguments...): every function of lib/circuits.lisp and lib/modulation.lisp.
pub static NATIVES: [NativeFunction; 1] = [NativeFunction { name: "circuit-function", call: call_circuit_function }];

pub fn call_circuit_function(arguments: &[Value]) -> Result<Value, String> {
    let [Value::Symbol(name), rest @ ..] = arguments else {
        return Err("circuit-function expects a name".to_string());
    };
    match (&**name, rest) {
        ("random-bits", [count, seed]) => modulation::build_random_bits(count, seed),
        ("text-to-bits", [text]) => modulation::convert_text_to_bits(text),
        ("bits-to-text", [bits]) => modulation::convert_bits_to_text(bits),
        ("nearest-points", [symbols, points]) => modulation::find_nearest_points(symbols, points),
        ("modulate", [symbols, samples, cycles]) => modulation::modulate_symbols(symbols, samples, cycles),
        ("demodulate", [signal, samples, cycles]) => modulation::demodulate_signal(signal, samples, cycles),
        ("add-noise", [signal, sigma, seed]) => modulation::add_gaussian_noise(signal, sigma, seed),
        ("simulate", [circuit, duration, rate]) => simulate_samples(circuit, duration, rate),
        _ => Err(format!("circuit-function: unknown {name} with {} arguments", rest.len())),
    }
}

/// simulate(circuit, duration, rate): one list per probe, from switch-on.
fn simulate_samples(circuit: &Value, duration: &Value, rate: &Value) -> Result<Value, String> {
    let netlist = Netlist::read_value(circuit)?;
    let duration = evaluate_number(duration, "simulate")?;
    let rate = evaluate_number(rate, "simulate")?;
    let count = (duration * rate).round();
    if !(count >= 1.0 && count <= 200_000.0) {
        return Err("simulate makes from 1 to 200000 samples: duration times rate".to_string());
    }
    let count = count as usize;
    let probes = netlist.list_probes();
    if probes.is_empty() {
        return Err("simulate needs a probe, like probe(\"out\")".to_string());
    }
    let step = 1.0 / rate;
    let substeps = scope::choose_substeps(&netlist, step).max(4);
    let run = simulate_switch_on(&netlist, &probes, step, count, substeps)?;
    let lists: Vec<Value> = run
        .values
        .iter()
        .map(|values| build_vector(values.iter().map(|value| modulation::build_rounded_number(*value)).collect()))
        .collect();
    if lists.len() == 1 {
        return Ok(lists.into_iter().next().unwrap_or(Value::Nothing));
    }
    Ok(build_vector(lists))
}
