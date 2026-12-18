//! The lisp VM cases live in tests/vm/*.lisp; these build sources too deep to write by hand.

use lunarsolve::machine::Machine;

fn evaluate_source(source: &str) -> String {
    match Machine::default().run_source(source) {
        Ok(value) => value.to_string(),
        Err(error) => error.to_string(),
    }
}

#[test]
fn rejects_deeply_nested_source() {
    assert!(evaluate_source(&"(".repeat(100_000)).contains("more than 200 nested expressions"));
    assert_eq!(
        evaluate_source(&format!("{}1{}", "(+ ".repeat(200), ")".repeat(200))),
        "1"
    );
}
