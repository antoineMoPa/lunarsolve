//! Checks the documentation list of lib/docs.lisp. The texts of `help name` are in
//! tests/math/docs.lisp.

use lunarsolve::api::ApiSession;
use lunarsolve::session::Session;

#[test]
fn help_with_a_keyword_needs_no_more_lines() {
    let mut session = Session::load_library().unwrap();
    assert!(!session.needs_more_lines("help for"));
    assert!(!session.needs_more_lines("help function"));
}

#[test]
fn every_example_runs() {
    let mut api = ApiSession::load_library().unwrap();
    let docs = api.list_docs_as_json();
    let docs = docs["docs"].as_array().unwrap();
    assert!(docs.len() > 100, "{} entries", docs.len());
    let examples: Vec<String> = docs
        .iter()
        .map(|doc| doc["example"].as_str().unwrap().to_string())
        .filter(|example| !example.is_empty())
        .collect();
    let workers: Vec<_> = (0..EXAMPLE_WORKERS)
        .map(|worker| {
            let own: Vec<String> = examples.iter().skip(worker).step_by(EXAMPLE_WORKERS).cloned().collect();
            std::thread::spawn(move || own.iter().for_each(|example| assert_example_runs(example)))
        })
        .collect();
    let failed = workers.into_iter().filter_map(|worker| worker.join().err()).count();
    assert_eq!(failed, 0, "an example failed, see the message above");
}

const EXAMPLE_WORKERS: usize = 4;

/// Runs in a fresh session, so the unknowns of one example do not leak into the next.
fn assert_example_runs(example: &str) {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(example);
    assert!(result.error.is_none(), "{example}: {:?}", result.error);
    assert!(!result.outputs.is_empty(), "{example} shows nothing");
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
    assert!(session.list_undocumented_names().unwrap().is_empty());
}
