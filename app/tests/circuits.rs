//! Checks the pictures of lib/circuits.lisp and lib/modulation.lisp: schematics, the scope's
//! simulation against known answers, and constellations. The text results live in
//! tests/math/circuits.lisp.

use lunarsolve::session::{Output, Session};
use lunarsolve::media::Media;

fn run_json(source: &str) -> serde_json::Value {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(source);
    assert!(result.error.is_none(), "{:?}", result.error);
    match result.outputs.into_iter().last() {
        Some(Output::Media(media @ Media::Picture(_))) => media.describe_as_json(),
        _ => panic!("no circuit picture from {source}"),
    }
}

fn read_numbers(json: &serde_json::Value) -> Vec<f64> {
    json.as_array().unwrap().iter().map(|value| value.as_f64().unwrap()).collect()
}

const RC: &str = "rc = schematic(voltage_source(\"in\", \"gnd\", 5), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 1e-6), probe(\"in\"), probe(\"out\"))\n";

#[test]
fn describes_a_schematic_with_labels_and_units() {
    let json = run_json(&format!("{RC}rc"));
    assert_eq!(json["kind"], "schematic");
    let parts = json["parts"].as_array().unwrap();
    assert_eq!(parts[0]["label"], "V1");
    assert_eq!(parts[0]["value"], "5 V");
    assert_eq!(parts[1]["value"], "1 kΩ");
    assert_eq!(parts[2]["value"], "1 µF");
    assert_eq!(parts[2]["nodes"], serde_json::json!(["out", "gnd"]));
    assert_eq!(json["probes"][1]["label"], "out");
}

#[test]
fn charges_a_capacitor_like_one_minus_exp() {
    // τ = 1 ms. At 5 ms on a 5 ms screen, the last point: 5*(1 - e^-5).
    let json = run_json(&format!("{RC}scope(rc, 5e-3)"));
    let out = read_numbers(&json["transient"]["values"][1]);
    let step = json["transient"]["step"].as_f64().unwrap();
    let at_tau = out[(1e-3 / step).round() as usize];
    assert!((at_tau - 5.0 * (1.0 - (-1.0f64).exp())).abs() < 0.01, "{at_tau}");
    assert!((out.last().unwrap() - 5.0 * (1.0 - (-5.0f64).exp())).abs() < 0.01);
    // Only constant sources: the steady state is flat, at 5 V.
    let steady = read_numbers(&json["steady"]["values"][1]);
    assert!(steady.iter().all(|value| (value - 5.0).abs() < 1e-6));
}

#[test]
fn finds_the_steady_state_of_a_square_wave_on_an_rc() {
    // τ = 2 ms, half period 5 ms: the low point is 5*e^-2.5/(1 + e^-2.5).
    let json = run_json(
        "rc = schematic(voltage_source(\"in\", 0, square(5, 100)), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 2e-6), probe(\"out\"))\nscope(rc)",
    );
    assert_eq!(json["period"].as_f64().unwrap(), 0.01);
    let steady = read_numbers(&json["steady"]["values"][0]);
    let low = steady.iter().copied().fold(f64::INFINITY, f64::min);
    let high = steady.iter().copied().fold(f64::NEG_INFINITY, f64::max);
    let expected = 5.0 * (-2.5f64).exp() / (1.0 + (-2.5f64).exp());
    assert!((low - expected).abs() < 0.02, "{low} vs {expected}");
    assert!((high - (5.0 - expected)).abs() < 0.02, "{high}");
}

#[test]
fn rings_an_rlc_at_its_resonance_in_steady_state() {
    // At resonance, L and C cancel: the resistor gets the whole source.
    let json = run_json(
        "f = 1/(2*pi*sqrt(10e-3*1e-6))\nc = schematic(voltage_source(\"in\", 0, sine(1, f)), inductor(\"in\", \"a\", 10e-3), capacitor(\"a\", \"out\", 1e-6), resistor(\"out\", 0, 10), probe(\"out\"))\nscope(c)",
    );
    let steady = read_numbers(&json["steady"]["values"][0]);
    let high = steady.iter().copied().fold(f64::NEG_INFINITY, f64::max);
    assert!((high - 1.0).abs() < 0.01, "{high}");
}

#[test]
fn adds_up_two_sources_with_an_exact_common_period() {
    let json = run_json(
        "c = schematic(voltage_source(\"a\", 0, sine(1, 1000)), voltage_source(\"b\", \"a\", sine(1, 1500)), resistor(\"b\", 0, 1e3), probe(\"b\"))\nscope(c)",
    );
    assert!((json["period"].as_f64().unwrap() - 0.002).abs() < 1e-12);
}

#[test]
fn explains_why_a_formula_source_has_no_steady_state() {
    let json = run_json("unknown t\nscope(schematic(voltage_source(\"a\", 0, exp(-t)), resistor(\"a\", 0, 1), probe(\"a\")), 1)");
    assert!(json["steady"].is_null());
    assert!(json["steadyNote"].as_str().unwrap().contains("formula of t"));
}

#[test]
fn draws_constellations_as_dots() {
    let json = run_json("constellation(qam([0, 0, 0, 0, 1, 1, 1, 1], 16), qam([0, 0, 0, 0], 16))");
    assert_eq!(json["display"], "dots");
    assert_eq!(read_numbers(&json["transient"]["values"][0]), vec![-3.0, 1.0]);
    assert_eq!(json["channels"].as_array().unwrap().len(), 4);
}

#[test]
fn smooths_a_rectified_sine_the_same_in_both_runs() {
    let json = run_json(
        "r = schematic(voltage_source(\"in\", 0, sine(10, 50)), diode(\"in\", \"out\"), resistor(\"out\", 0, 1e3), capacitor(\"out\", 0, 47e-6), probe(\"out\"))\nscope(r, 0.4)",
    );
    // Twenty periods are 8 RC, so the switch-on run has settled: its last period is the steady one.
    let transient = read_numbers(&json["transient"]["values"][0]);
    let steady = read_numbers(&json["steady"]["values"][0]);
    let gap = transient[1900..].iter().zip(&steady[1900..]).map(|(a, b)| (a - b).abs()).fold(0.0, f64::max);
    assert!(gap < 0.02, "{gap}");
    let high = steady.iter().copied().fold(f64::NEG_INFINITY, f64::max);
    assert!(high > 9.1 && high < 9.4, "{high}");
}

#[test]
fn lets_two_transistors_oscillate() {
    let json = run_json(
        "osc = schematic(voltage_source(\"vcc\", 0, 5), resistor(\"vcc\", \"c1\", 1e3), resistor(\"vcc\", \"c2\", 1.1e3), resistor(\"vcc\", \"b1\", 47e3), resistor(\"vcc\", \"b2\", 47e3), capacitor(\"c1\", \"b2\", 1e-6), capacitor(\"c2\", \"b1\", 1e-6), npn(\"c1\", \"b1\", 0), npn(\"c2\", \"b2\", 0), probe(\"c1\"))\nscope(osc, 0.4)",
    );
    let values = read_numbers(&json["transient"]["values"][0]);
    let step = json["transient"]["step"].as_f64().unwrap();
    let rises: Vec<usize> = (1..values.len()).filter(|k| values[k - 1] < 2.5 && values[*k] >= 2.5).collect();
    assert!(rises.len() >= 4, "{rises:?}");
    // Each half lasts RC·ln((2·5 - 0.7 - 0.6)/(5 - 0.6)), a bit under the ln(2) of textbooks.
    let period = (rises[rises.len() - 1] - rises[1]) as f64 * step / (rises.len() - 2) as f64;
    assert!((0.050..0.068).contains(&period), "{period}");
    assert!(json["steady"].is_null());
    assert!(json["steadyNote"].as_str().unwrap().contains("oscillates"));
}
