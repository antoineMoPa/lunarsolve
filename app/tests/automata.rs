//! Checks `//`, the bit functions, `automaton`, `life` and `bitplot`.

use lunarsolve::session::{Output, Session};
use lunarsolve::media::Media;

/// Runs one cell. Returns what it shows as text, and the error if there is one.
fn run_math(source: &str) -> Vec<String> {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(source);
    let mut shown: Vec<String> = result
        .outputs
        .iter()
        .map(|output| match output {
            Output::Formula { text, .. } | Output::Text(text) => text.clone(),
            Output::Media(media) => media.describe_as_text(),
            Output::Plot(_) => "plot".to_string(),
        })
        .collect();
    shown.extend(result.error.map(|error| error.message));
    shown
}

fn run_one(source: &str) -> String {
    run_math(source).pop().unwrap()
}

fn run_media(source: &str) -> Media {
    let mut session = Session::load_library().unwrap();
    let result = session.run_cell(source);
    assert!(result.error.is_none(), "{:?}", result.error);
    match result.outputs.into_iter().next() {
        Some(Output::Media(media)) => media,
        _ => panic!("no media from {source}"),
    }
}

#[test]
fn divides_whole_numbers_rounding_down() {
    for (source, expected) in [
        ("7 // 2", "3"),
        ("-7 // 2", "-4"),
        ("7 // -2", "-4"),
        ("2 * 7 // 2", "7"),
        ("7 // 2 * 3", "9"),
        ("(2^70 + 1) // 2^69", "2"),
        ("7/2", "7/2"),
    ] {
        assert_eq!(run_one(source), expected, "{source}");
    }
    assert!(run_one("1 // 0").contains("cannot divide by 0"));
    assert!(run_one("7 // (1/2)").contains("expects integers"));
}

#[test]
fn computes_exact_bits() {
    for (source, expected) in [
        ("xor(12, 10)", "6"),
        ("bitand(12, 10)", "8"),
        ("bitor(12, 10)", "14"),
        ("xor(-1, 5)", "-6"),
        ("xor(2^80, 2^80 + 3)", "3"),
    ] {
        assert_eq!(run_one(source), expected, "{source}");
    }
    assert!(run_one("xor(1/2, 1)").contains("expects integers"));
}

#[test]
fn draws_rule_30_rows() {
    let Media::Image { width, height, channels, pixels } = run_media("automaton(30, 9, 4)") else {
        panic!("not an image");
    };
    assert_eq!((width, height, channels), (9, 4, 1));
    let rows: Vec<String> = pixels
        .chunks(width)
        .map(|row| row.iter().map(|level| if *level > 0 { '#' } else { '.' }).collect())
        .collect();
    assert_eq!(rows, ["....#....", "...###...", "..##..#..", ".##.####."]);
}

#[test]
fn draws_automaton_with_default_size() {
    assert_eq!(run_one("automaton(110)"), "image 201x100 (gray)");
    assert_eq!(run_one("automaton(110, 51, 20)"), "image 51x20 (gray)");
    assert!(run_one("automaton(256)").contains("from 0 to 255"));
}

#[test]
fn describes_life_starts() {
    assert_eq!(run_one("life(\"glider\")"), "life 64x64 (B3/S23)");
    assert_eq!(run_one("life(\"random\", \"B36/S23\")"), "life 128x128 (B36/S23)");
    assert_eq!(run_one("life([[1, 1], [1, 1]])"), "life 64x64 (B3/S23)");
    assert!(run_one("life(\"hello\")").contains("glider"));
    assert!(run_one("life(\"glider\", \"B9/S1\")").contains("looks like"));
    assert!(run_one("life([[2, 0]])").contains("only 0 and 1"));
    let Media::Picture(start) = run_media("life([[1, 1], [1, 1]])") else { panic!("not a life") };
    assert_eq!(start["kind"], "life");
    let cells = start["cells"].as_array().unwrap();
    assert_eq!(cells.len(), 64 * 64);
    assert_eq!(cells.iter().map(|cell| cell.as_f64().unwrap()).sum::<f64>(), 4.0);
    assert_eq!(cells[31 * 64 + 31], 1.0);
    let Media::Picture(random) = run_media("life(\"random\", \"b63/s32\")") else { panic!("not a life") };
    assert!(random["cells"].is_null());
    assert_eq!(random["birth"], serde_json::json!([3, 6]));
    assert_eq!(random["rule"], "B36/S23");
}

#[test]
fn compiles_bitplot_formulas() {
    let Media::Picture(description) = run_media("bitplot(mod(xor(i, j), j // i) < 1)") else {
        panic!("not a bitplot");
    };
    assert_eq!(description["formula"], "mod(xor(i, j), j // i) < 1");
    assert_eq!(description["glsl"], "(modulo_whole((i ^ j), divide_whole(j, i)) < 1)");
    let Media::Picture(description) = run_media("bitplot(xor(i, j) - i < mod(t, 5000))") else {
        panic!("not a bitplot");
    };
    assert_eq!(description["glsl"], "(((i ^ j) - i) < modulo_whole(t, 5000))");
    let Media::Picture(description) = run_media("bitplot(bitor(i, bitand(j, 3)))") else {
        panic!("not a bitplot");
    };
    assert_eq!(description["glsl"], "((i | (j & 3)) != 0)");
    assert_eq!(description["view"], serde_json::json!([0, 0, 256]));
    let Media::Picture(description) = run_media("bitplot(xor(i, j) < 9, -500, 7, 640)") else {
        panic!("not a bitplot");
    };
    assert_eq!(description["view"], serde_json::json!([-500, 7, 640]));
}

#[test]
fn rejects_bad_bitplot_formulas() {
    assert!(run_one("bitplot(i / j)").contains("//"));
    assert!(run_one("bitplot(x < 1)").contains("only knows i, j and t"));
    assert!(run_one("bitplot(i + (j < 1))").contains("expected a number"));
    assert!(run_one("bitplot(sin(i))").contains("knows xor"));
    assert!(run_one("bitplot(i, j)").contains("bitplot(formula"));
    assert!(run_one("bitplot(i < 1, 0, 0, 0)").contains("above 0"));
}
