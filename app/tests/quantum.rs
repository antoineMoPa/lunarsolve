//! Checks lib/quantum.lisp: random measurements and the pictures of circuits. The exact results
//! live in tests/math/quantum.lisp.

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
        Some(Output::Media(media @ Media::Picture(_))) => media.describe_as_json(),
        _ => panic!("no quantum picture from {source}"),
    }
}

#[test]
fn measures_only_possible_outcomes() {
    let shown = run_one("measure(circuit_state(2, [H, 1], [CNOT, 1, 2]), 400)");
    assert!(shown.starts_with("[[00, ") && shown.contains("[11, ") && !shown.contains("[01"), "{shown}");
}

#[test]
fn describes_circuits_for_the_page() {
    let json = run_json("circuit(2, [H, 1], [CNOT, 1, 2], [\"Mine\", SWAP, 2, 1])");
    assert_eq!(json["steps"][0], serde_json::json!({ "label": "H", "qubits": [1], "controls": 0 }));
    assert_eq!(json["steps"][1], serde_json::json!({ "label": "X", "qubits": [1, 2], "controls": 1 }));
    assert_eq!(json["steps"][2]["label"], "Mine");
    assert_eq!(json["states"].as_array().unwrap().len(), 4, "the start and one state per step");
    // An entangled qubit has no direction of its own.
    assert_eq!(json["states"][2]["bloch"][0], serde_json::json!([0, 0, 0]));
}

#[test]
fn animates_states_with_t() {
    let json = run_json("unknown t\nbloch(Ry(t) * ket(\"0\"))");
    assert!(json["time"].is_array());
    assert_eq!(json["states"].as_array().unwrap().len(), 120);
    assert_eq!(json["states"][0]["bloch"][0], serde_json::json!([0, 0, 1]));
}
