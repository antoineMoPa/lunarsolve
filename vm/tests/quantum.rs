//! Checks lib/quantum.lisp: states, gates, circuits, measurements and their pictures.

use lunarsolve::session::{Output, Session};
use lunarsolve::signal::media::Media;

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
        Some(Output::Media(media @ Media::Quantum(_))) => media.describe_as_json(),
        _ => panic!("no quantum picture from {source}"),
    }
}

#[test]
fn builds_states_and_applies_gates_exactly() {
    for (source, expected) in [
        ("ket(\"0\")", "[1, 0]"),
        ("ket(\"10\")", "[0, 0, 1, 0]"),
        ("ket(3, 2)", "[0, 0, 0, 1]"),
        ("ket(\"+\")", "[sqrt(2)/2, sqrt(2)/2]"),
        ("H * ket(\"0\")", "[sqrt(2)/2, sqrt(2)/2]"),
        ("probabilities([3/5, 4i/5])", "[9/25, 16/25]"),
        ("probabilities(ket(\"-\"))", "[1/2, 1/2]"),
        ("H * Z * H", "[[0, 1], [1, 0]]"),
        ("dagger(H) * H", "[[1, 0], [0, 1]]"),
        ("T * T == S", "true"),
        ("phase(pi/4) == T", "true"),
        ("Rx(pi) * ket(\"0\")", "[0, -i]"),
        ("tensor(ket(\"1\"), ket(\"0\")) == ket(\"10\")", "true"),
        ("on(X, 2, 2) * ket(\"00\")", "[0, 1, 0, 0]"),
        ("controlled(X) == CNOT", "true"),
        ("controlled(X, 2, 1, 2) * ket(\"01\")", "[0, 0, 0, 1]"),
        ("CCX * ket(\"110\")", "[0, 0, 0, 0, 0, 0, 0, 1]"),
        ("collapse(ket(\"++\"), 1, 0)", "[sqrt(2)/2, sqrt(2)/2, 0, 0]"),
        ("circuit_state(2, [H, 1], [CNOT, 1, 2])", "[sqrt(2)/2, 0, 0, sqrt(2)/2]"),
        ("circuit_state(3, [CNOT, 3, 1], [X, 3], [CNOT, 3, 1])", "[0, 0, 0, 0, 0, 1, 0, 0]"),
        ("qft(2) * ket(\"01\")", "[1/2, i/2, -1/2, -i/2]"),
    ] {
        assert_eq!(run_one(source), expected, "{source}");
    }
}

#[test]
fn measures_only_possible_outcomes() {
    let shown = run_one("measure(circuit_state(2, [H, 1], [CNOT, 1, 2]), 400)");
    assert!(shown.starts_with("[[00, ") && shown.contains("[11, ") && !shown.contains("01"), "{shown}");
    assert_eq!(run_one("measure(ket(\"1\"), 5)"), "[[1, 5]]");
}

#[test]
fn finds_the_marked_state_with_grover() {
    let shown = run_one("circuit(3, [H, 1], [H, 2], [H, 3], [oracle(\"101\"), 1, 2, 3], [diffusion(3), 1, 2, 3], [oracle(\"101\"), 1, 2, 3], [diffusion(3), 1, 2, 3])");
    assert!(shown.contains("|101>  94.5%"), "{shown}");
}

#[test]
fn describes_circuits_for_the_page() {
    let json = run_json("circuit(2, [H, 1], [CNOT, 1, 2], [\"Mine\", SWAP, 2, 1])");
    assert_eq!(json["steps"][0], serde_json::json!({ "label": "H", "qubits": [1], "controls": 0 }));
    assert_eq!(json["steps"][1], serde_json::json!({ "label": "X", "qubits": [1, 2], "controls": 1 }));
    assert_eq!(json["steps"][2]["label"], "Mine");
    assert_eq!(json["states"].as_array().unwrap().len(), 4, "the start and one state per step");
    // An entangled qubit has no direction of its own.
    assert_eq!(json["states"][2]["bloch"][0], serde_json::json!([0.0, 0.0, 0.0]));
}

#[test]
fn animates_states_with_t() {
    let json = run_json("unknown t\nbloch(Ry(t) * ket(\"0\"))");
    assert!(json["time"].is_array());
    assert_eq!(json["states"].as_array().unwrap().len(), 120);
    assert_eq!(json["states"][0]["bloch"][0], serde_json::json!([0.0, 0.0, 1.0]));
}

#[test]
fn explains_wrong_input() {
    assert!(run_one("ket(\"2\")").contains("ket reads 0, 1, +, - and i"));
    assert!(run_one("circuit(2, [CNOT, 1, 1])").contains("twice"));
    assert!(run_one("circuit(2, [H, 3])").contains("qubits from 1 to 2"));
    assert!(run_one("circuit(2, [CNOT, 1])").contains("gate on 2 qubits for 1 qubits"));
    assert!(run_one("probabilities([1, 2, 3])").contains("expects a state"));
}
