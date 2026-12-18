//! Checks the pixels of `automaton` and the pictures of `life` and `bitplot`. The text results
//! live in tests/math/automata.lisp.

use lunarsolve::session::{Output, Session};
use lunarsolve::media::Media;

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
fn describes_life_starts() {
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
