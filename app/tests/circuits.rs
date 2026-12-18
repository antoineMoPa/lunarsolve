//! Checks lib/circuits.lisp, lib/transfer.lisp and lib/modulation.lisp: schematics, the scope's
//! simulation against known answers, exact transfer functions, and QAM/PSK round trips.

use lunarsolve::session::{Output, Session};
use lunarsolve::media::Media;

/// Runs one cell. Returns what its last output shows as text, or its error.
fn run_one(source: &str) -> String {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(source);
    if let Some(error) = result.error {
        return error.message;
    }
    match result.outputs.last() {
        Some(Output::Formula { text, .. } | Output::Text(text)) => text.clone(),
        Some(Output::Media(media)) => media.describe_as_text(),
        _ => panic!("nothing shown by {source}"),
    }
}

fn run_json(source: &str) -> serde_json::Value {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(source);
    assert!(result.error.is_none(), "{:?}", result.error);
    match result.outputs.into_iter().last() {
        Some(Output::Media(media @ Media::Circuit(_))) => media.describe_as_json(),
        _ => panic!("no circuit picture from {source}"),
    }
}

fn read_numbers(json: &serde_json::Value) -> Vec<f64> {
    json.as_array().unwrap().iter().map(|value| value.as_f64().unwrap()).collect()
}

const RC: &str = "rc = schematic(voltage_source(\"in\", \"gnd\", 5), resistor(\"in\", \"out\", 1e3), capacitor(\"out\", 0, 1e-6), probe(\"in\"), probe(\"out\"))\n";

#[test]
fn reads_scientific_numbers_exactly() {
    for (source, expected) in [("1e-6", "1/1000000"), ("4.7e3", "4700"), ("2.2E+2", "220"), ("2e", "2*e")] {
        assert_eq!(run_one(source), expected, "{source}");
    }
}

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
fn gives_exact_transfer_functions() {
    for (source, expected) in [
        (format!("{RC}transfer(rc, \"out\")"), "1000/(s + 1000)"),
        (
            "transfer(schematic(voltage_source(\"in\", 0, 1), inductor(\"in\", \"out\", 1), capacitor(\"out\", 0, 1)), \"out\")".to_string(),
            "1/(s^2 + 1)",
        ),
        (
            "transfer(schematic(voltage_source(\"in\", 0, 5), resistor(\"in\", \"out\", 1e3), resistor(\"out\", 0, 1e3)), \"out\")".to_string(),
            "1/2",
        ),
    ] {
        assert_eq!(run_one(&source), expected, "{source}");
    }
}

#[test]
fn reports_mistakes_in_circuits() {
    assert!(run_one("resistor(\"a\", \"a\", 1)").contains("to itself"));
    assert!(run_one("resistor(\"a\", \"b\", -1)").contains("above 0"));
    assert!(run_one("scope(schematic(resistor(\"a\", 0, 1), probe(\"zz\")))").contains("no part touches"));
    assert!(run_one("scope(schematic(voltage_source(\"a\", 0, 1), voltage_source(\"a\", 0, 2), probe(\"a\")))").contains("no single solution"));
}

#[test]
fn maps_bits_to_gray_coded_symbols() {
    for (source, expected) in [
        ("psk([0, 1], 2)", "[1, -1]"),
        ("qam([0, 0, 0, 0], 16)", "[-3 - 3*i]"),
        ("qam([0, 0, 1, 0], 16)", "[-3 + 3*i]"),
        ("qam([1, 0, 0, 0], 16)", "[3 - 3*i]"),
        ("psk([0, 0], 4)", "[sqrt(2)*i/2 + sqrt(2)/2]"),
        ("text_to_bits(\"A\")", "[0, 1, 0, 0, 0, 0, 0, 1]"),
        ("bits_to_text(text_to_bits(\"Moon\"))", "Moon"),
        ("bit_errors([1, 0, 1], [1, 1, 1])", "1"),
        ("random_bits(8, 3) == random_bits(8, 3)", "true"),
    ] {
        assert_eq!(run_one(source), expected, "{source}");
    }
}

#[test]
fn sends_a_text_through_qam_and_back() {
    for order in [4, 16, 64] {
        let source = format!(
            "bits = text_to_bits(\"lunar\")\nback = demodulate(add_noise(modulate(qam(bits, {order}), 16, 2), 0.05, 7), 16, 2)\nbits_to_text(qam_bits(back, {order}))"
        );
        assert_eq!(run_one(&source), "lunar", "qam {order}");
    }
    let source = "bits = text_to_bits(\"lunar\")\nbits_to_text(psk_bits(demodulate(modulate(psk(bits, 8), 32, 3), 32, 3), 8))";
    assert_eq!(run_one(source), "lunar");
}

#[test]
fn sends_qam_through_a_tuned_rlc_channel() {
    let source = "bits = text_to_bits(\"Moon\")\nwave = modulate(qam(bits, 16), 32, 4)\nrate = 32000\n\
        channel = schematic(voltage_source(\"tx\", 0, samples(wave, rate)), resistor(\"tx\", \"a\", 10), inductor(\"a\", \"b\", 10e-3), capacitor(\"b\", \"rx\", 158e-9), resistor(\"rx\", 0, 100), probe(\"rx\"))\n\
        received = simulate(channel, length(wave)/rate, rate)\n\
        bits_to_text(qam_bits(demodulate(received, 32, 4) * 11/10, 16))";
    assert_eq!(run_one(source), "Moon");
}

#[test]
fn draws_constellations_as_dots() {
    let json = run_json("constellation(qam([0, 0, 0, 0, 1, 1, 1, 1], 16), qam([0, 0, 0, 0], 16))");
    assert_eq!(json["display"], "dots");
    assert_eq!(read_numbers(&json["transient"]["values"][0]), vec![-3.0, 1.0]);
    assert_eq!(json["channels"].as_array().unwrap().len(), 4);
}
