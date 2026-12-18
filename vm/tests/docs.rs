//! Checks `help name` and the documentation list of lib/docs.lisp.

use lunarsolve::api::ApiSession;
use lunarsolve::session::{Output, Session};

fn run_text(session: &mut Session, source: &str) -> String {
    let result = session.run_cell(source);
    assert!(result.error.is_none(), "{source}: {:?}", result.error);
    match result.outputs.last() {
        Some(Output::Text(text)) => text.clone(),
        _ => panic!("{source} shows no text"),
    }
}

#[test]
fn help_shows_the_parameters_of_a_function() {
    let mut session = Session::load_library().unwrap();
    for source in ["help derive", "help(derive)"] {
        let text = run_text(&mut session, source);
        assert!(text.starts_with("derive(formula, unknown)\n"), "{text}");
        assert!(text.contains("\n  unknown  the variable"), "{text}");
        assert!(text.contains("Example: unknown x; derive(x^3)"), "{text}");
    }
}

#[test]
fn help_names_keywords_and_constants() {
    let mut session = Session::load_library().unwrap();
    assert!(run_text(&mut session, "help for").starts_with("for k in"));
    assert!(run_text(&mut session, "help pi").starts_with("pi\n"));
    assert!(!session.needs_more_lines("help for"));
    assert!(!session.needs_more_lines("help function"));
}

#[test]
fn help_without_a_name_keeps_the_overview() {
    let mut session = Session::load_library().unwrap();
    assert!(run_text(&mut session, "help").starts_with("Try these"));
    assert!(run_text(&mut session, "help nope").starts_with("no help for nope"));
}

#[test]
fn every_example_runs() {
    let mut api = ApiSession::load_library().unwrap();
    let docs = api.list_docs_as_json();
    let docs = docs["docs"].as_array().unwrap();
    assert!(docs.len() > 100, "{} entries", docs.len());
    for doc in docs {
        let example = doc["example"].as_str().unwrap();
        if example.is_empty() {
            continue;
        }
        // A fresh session, so the unknowns of one example do not leak into the next.
        let mut session = Session::load_library().unwrap();
        let result = session.run_cell(example);
        assert!(result.error.is_none(), "{example}: {:?}", result.error);
        assert!(!result.outputs.is_empty(), "{example} shows nothing");
    }
}

#[test]
fn every_entry_has_its_fields() {
    let mut api = ApiSession::load_library().unwrap();
    let docs = api.list_docs_as_json();
    for doc in docs["docs"].as_array().unwrap() {
        for field in ["name", "group", "signature", "summary"] {
            assert!(!doc[field].as_str().unwrap().is_empty(), "{doc}");
        }
        for parameter in doc["parameters"].as_array().unwrap() {
            assert!(!parameter["text"].as_str().unwrap().is_empty(), "{doc}");
        }
    }
    let derive = docs["docs"]
        .as_array()
        .unwrap()
        .iter()
        .find(|doc| doc["name"] == "derive")
        .unwrap();
    assert_eq!(derive["group"], "Calculus");
    assert_eq!(derive["parameters"][1]["name"], "unknown");
}

#[test]
fn every_library_name_is_documented() {
    let mut session = Session::load_library().unwrap();
    assert_eq!(session.list_undocumented_names().unwrap(), Vec::<String>::new());
    // The check that refuses a library finds a name without documentation.
    session.run_cell("twice(n) = 2n");
    assert_eq!(session.list_undocumented_names().unwrap(), vec!["twice"]);
}

#[test]
fn documents_math_functions_with_double_hash_lines() {
    let mut session = Session::load_library().unwrap();
    session.run_cell("## Doubles a number.\n## n: any number\n## example: twice(4)\ntwice(n) = 2n");
    let text = run_text(&mut session, "help twice");
    assert_eq!(
        text,
        "twice(n)\n  Doubles a number.\n\n  n  any number\n\n  Example: twice(4)"
    );
    assert!(session.list_undocumented_names().unwrap().is_empty());
    // clear forgets the documentation of the program, not the library's.
    session.run_cell("clear");
    assert!(run_text(&mut session, "help twice").starts_with("no help for twice"));
    assert!(run_text(&mut session, "help expand").starts_with("expand(formula)"));
}

#[test]
fn a_double_hash_after_code_stays_a_comment() {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell("x = 1 ## not documentation\nx + 1");
    assert!(result.error.is_none(), "{:?}", result.error);
    let result = session.run_cell("## alone at the end");
    assert!(result.error.is_none(), "{:?}", result.error);
}

#[test]
fn rules_take_their_signature_from_the_first_line() {
    let mut session = Session::load_library().unwrap();
    let text = run_text(&mut session, "help derive");
    assert!(text.starts_with("derive(formula, unknown)\n  The derivative of formula."), "{text}");
}
