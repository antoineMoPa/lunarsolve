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
    assert!(session.list_undocumented_names().unwrap().is_empty());
}
