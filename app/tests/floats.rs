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
