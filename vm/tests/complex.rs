//! Complex numbers: the imaginary unit i is the symbol ⅈ in the library.

use lunarsolve::session::{Output, Session};

fn show(session: &mut Session, source: &str) -> (String, String) {
    let result = session.run_cell(source);
    if let Some(error) = result.error {
        return (error.message, String::new());
    }
    match result.outputs.into_iter().last() {
        Some(Output::Formula { text, latex }) => (text, latex),
        _ => panic!("{source} shows no formula"),
    }
}

fn assert_results(cases: &[(&str, &str)]) {
    let mut session = Session::load_library().unwrap();
    session.run_cell("unknown x, y");
    for (source, expected) in cases {
        assert_eq!(show(&mut session, source).0, *expected, "{source}");
    }
}

#[test]
fn calculates_with_the_imaginary_unit() {
    assert_results(&[
        ("i^2", "-1"),
        ("i^3", "-i"),
        ("i^4", "1"),
        ("i^101", "i"),
        ("i^-1", "-i"),
        ("3i", "3*i"),
        ("(1+2i)*(3-i)", "5 + 5*i"),
        ("(2+3i)*(2-3i)", "13"),
        ("1/(1+i)", "1/2 - i/2"),
        ("(2+i)/(1+i)", "3/2 - i/2"),
        ("1/i", "-i"),
        ("(1+i)^2", "2*i"),
        ("(1+i)^-2", "-i/2"),
        ("sqrt(-4)", "2*i"),
        ("sqrt(-8)", "2*sqrt(2)*i"),
        ("exp(i*pi)", "-1"),
        ("exp(i*pi/2)", "i"),
        ("exp(2 + i*pi)", "-exp(2)"),
        ("x + 2i", "x + 2*i"),
        ("derive(x*i, x)", "i"),
    ]);
}

#[test]
fn takes_complex_numbers_apart() {
    assert_results(&[
        ("re(3+4i)", "3"),
        ("im(3+4i)", "4"),
        ("conj(3+4i)", "3 - 4*i"),
        ("abs(3+4i)", "5"),
        ("abs(1+i)", "sqrt(2)"),
        ("arg(1+i)", "pi/4"),
        ("arg(-1)", "pi"),
        ("arg(-i)", "-pi/2"),
        ("re(x + 2i)", "x"),
        ("abs(x + i)", "sqrt(x^2 + 1)"),
    ]);
}

#[test]
fn keeps_i_usable_as_a_variable_and_prints_latex() {
    let mut session = Session::load_library().unwrap();
    assert_eq!(show(&mut session, "total = 0\nfor i in 1..3\n  total = total + i\nend\ntotal").0, "6");
    assert_eq!(show(&mut session, "i = 5\ni").0, "5");
    let mut session = Session::load_library().unwrap();
    assert_eq!(show(&mut session, "1/2 + 3i/2").1, "\\frac{1}{2} + \\frac{3 i}{2}".replace("3 i", "3 \\, i"));
}
