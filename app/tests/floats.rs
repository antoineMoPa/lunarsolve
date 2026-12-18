//! Packed float vectors, seeded random numbers, registered float functions and lisp pictures.

use lunarsolve::json::convert_value_to_json;
use lunarsolve::machine::Machine;
use lunarsolve::media::Media;

fn evaluate_lisp(source: &str) -> String {
    lunarsolve::prepare_engine();
    match Machine::default().run_source(source) {
        Ok(value) => value.to_string(),
        Err(error) => error.to_string(),
    }
}

#[test]
fn builds_and_combines_floats() {
    lunarsolve::prepare_engine();
    let cases = [
        ("(floats 1 2 3)", "(floats 1 2 3)"),
        ("(floats-count (floats-range 0 0.5 5))", "5"),
        ("(floats-add (floats 1 2) (floats 10 20))", "(floats 11 22)"),
        ("(floats-multiply 2 (floats 1 2 3))", "(floats 2 4 6)"),
        ("(floats-slice (floats 1 2 3 4) 1 3)", "(floats 2 3)"),
        ("(floats-pick (floats 0 1 2 3 4 5) 1 2)", "(floats 1 3 5)"),
        ("(floats-sum (floats 1 2 3))", "6"),
        ("(floats-map '(+ (* 2 x) y) '(x y) (floats 1 2) (floats 10 20))", "(floats 12 24)"),
        ("(floats-map '(relu x) 'x (floats -1 2))", "(floats 0 2)"),
        ("(floats-to-list (floats 1 2))", "([] 1 2)"),
        ("(floats (list (floats 1 2) 3 (floats 4)))", "(floats 1 2 3 4)"),
        ("(floats-select (floats 10 20 30) (floats 2 0 2))", "(floats 30 10 30)"),
        ("(floats-histogram (floats 0.1 0.5 0.6 2) (floats 0 0.5 1))", "(floats 1 2)"),
        ("(count-items (floats 1 2))", "2"),
        ("(= (random-floats 4 7) (random-floats 4 7))", "true"),
        ("(= (random-floats 4 7) (random-floats 4 8))", "false"),
        ("(floats-add (floats 1 2) (floats 1 2 3))", "run error: floats-add: the lengths differ (2 and 3)"),
    ];
    for (source, expected) in cases {
        assert_eq!(evaluate_lisp(source), expected, "source: {source}");
    }
}

#[test]
fn draws_gaussian_noise_around_zero() {
    let mean = evaluate_lisp("(/ (floats-sum (gaussian-floats 20000 3)) 20000)");
    let mean: f64 = mean.parse().unwrap_or_else(|_| {
        let (n, d) = mean.split_once('/').unwrap();
        n.parse::<f64>().unwrap() / d.parse::<f64>().unwrap()
    });
    assert!(mean.abs() < 0.05, "mean {mean}");
}

#[test]
fn turns_a_lisp_picture_into_json() {
    lunarsolve::prepare_engine();
    let value = Machine::default()
        .run_source("(list 'picture (list 'json-object \"kind\" \"scope\" \"text\" \"a scope\" \"trace\" (floats 1 2) \"names\" '(a b)))")
        .unwrap();
    let media = Media::read_value(&value).unwrap();
    assert_eq!(media.describe_as_text(), "a scope");
    let json = media.describe_as_json();
    assert_eq!(json["kind"], "scope");
    assert_eq!(json["trace"], serde_json::json!([1.0, 2.0]));
    assert_eq!(json["names"], serde_json::json!(["a", "b"]));
    assert!(convert_value_to_json(&value).is_ok());
}
