//! Runs the lisp library in /lib on math text.

use std::path::Path;

use lunarsolve::error::Error;
use lunarsolve::machine::Machine;
use lunarsolve::session::{Output, Session};
use lunarsolve::value::Value;

fn load_math_library() -> Machine {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    machine.run_file(Path::new("../lib/math.lisp")).unwrap();
    machine
}

fn call_with_text(machine: &mut Machine, function: &str, text: &str) -> String {
    let call = vec![Value::Symbol(function.into()), Value::build_text(text)];
    match machine.run_expressions(&[Value::List(call.into())]) {
        Ok(value) => value.format_for_reading(),
        Err(Error::Run(message)) => message,
        Err(error) => error.to_string(),
    }
}

fn assert_results(cases: &[(&str, &str)]) {
    let mut machine = load_math_library();
    call_with_text(&mut machine, "run-math", "unknown x, y, a, b, c");
    for (text, expected) in cases {
        let result = call_with_text(&mut machine, "run-math", text);
        assert_eq!(result, *expected, "math: {text:.200}");
    }
}

/// Also checks that each result, typed back in, gives itself.
fn assert_formulas(cases: &[(&str, &str)]) {
    assert_results(cases);
    let results: Vec<(&str, &str)> = cases.iter().map(|(_, result)| (*result, *result)).collect();
    assert_results(&results);
}

#[test]
fn calculates_numbers() {
    assert_formulas(&[
        ("1 + 2*3", "7"),
        ("(1+2)*3", "9"),
        ("10-3-2", "5"),
        ("8/4/2", "1"),
        ("-2^2", "-4"),
        ("2^3^2", "512"),
        ("2^-1", "1/2"),
        ("0.1+0.2", "3/10"),
        ("2^100", "1267650600228229401496703205376"),
        ("floor(-7/2)", "-4"),
    ]);
}

#[test]
fn simplifies_formulas() {
    assert_formulas(&[
        ("x+x", "2*x"),
        ("1+x", "x + 1"),
        ("x-(x+1)", "-1"),
        ("2*(x+1)-2*x", "2"),
        ("3*x + y - x + 2*y", "2*x + 3*y"),
        ("x*x^2", "x^3"),
        ("x/x", "1"),
        ("(2*x)^3", "8*x^3"),
        ("b*a-a*b", "0"),
        ("1/(2*x)", "1/(2*x)"),
        ("a/b/c", "a/(b*c)"),
        ("-x/2", "-x/2"),
        ("x^(-y)", "x^(-y)"),
        ("(x+1)/(x-1)", "(x + 1)/(x - 1)"),
        ("sqrt(x)^2", "x"),
        ("sqrt(x^2)", "sqrt(x^2)"),
        ("sqrt(8)", "2*sqrt(2)"),
        ("sqrt(6)/2", "sqrt(6)/2"),
        ("sqrt(-3)", "sqrt(3)*i"),
        ("1/sqrt(2)", "sqrt(2)/2"),
        ("8^(1/3)", "2"),
        ("sqrt(4*x)", "2*sqrt(x)"),
        ("exp(x)*exp(y)/exp(x)", "exp(y)"),
        ("sin(-x) + cos(-x)", "cos(x) - sin(x)"),
        ("cos(2*x)", "cos(2*x)"),
        ("cos(2*x) + 2*sin(x)^2", "1"),
        ("sin(2*x)/cos(x)", "2*sin(x)"),
        ("abs(-2*x)", "2*abs(x)"),
        ("(x+1)^2 - x^2 - 2*x - 1", "0"),
        ("(x+1)^2", "(x + 1)^2"),
        ("expand((x+1)^2)", "x^2 + 2*x + 1"),
        ("sin(x)^2 + cos(x)^2", "1"),
        ("(x^2-1)/(x-1)", "x + 1"),
        ("1/(x-1) - 1/(x+1)", "2/(x^2 - 1)"),
        ("sin((x+1)^2 - x^2)", "sin(2*x + 1)"),
        ("2**3 + x**2", "x^2 + 8"),
        ("sqrt(2)*sqrt(2)", "2"),
        ("sqrt(x+1)*sqrt(x+1)*(x+1)", "(x + 1)^2"),
        ("2^100000", "2^100000"),
    ]);
    assert_results(&[
        ("1/0", "division by zero"),
        ("1/(x-x)", "division by zero"),
        ("x + true", "cannot calculate with true"),
        ("[1] + x", "cannot calculate with [1]"),
    ]);
}

#[test]
fn derives_formulas() {
    assert_formulas(&[
        ("derive(1/x)", "-1/x^2"),
        ("derive(5)", "0"),
        ("derive(x^3 + 2*x)", "3*x^2 + 2"),
        ("derive(y^2, y)", "2*y"),
        ("derive(a*x^2, x)", "2*a*x"),
        ("derive(derive(x^3))", "6*x"),
        ("derive(sin(x^2))", "2*x*cos(x^2)"),
        ("derive(x*cos(x))", "-x*sin(x) + cos(x)"),
        ("derive(exp(2*x))", "2*exp(2*x)"),
        ("derive(ln(x))", "1/x"),
        ("derive(sqrt(x))", "1/(2*sqrt(x))"),
        ("derive(abs(x))", "abs(x)/x"),
        ("derive(atan(x))", "1/(x^2 + 1)"),
        ("derive(x^x)", "x^x*(ln(x) + 1)"),
        ("derive(2^x)", "ln(2)*2^x"),
    ]);
    assert_results(&[
        ("derive(a*x)", "name the variable, like derive(a*x, x)"),
        (
            "derive(x, 2)",
            "derive needs an unknown as its second argument",
        ),
        (
            "unknown g(x); derive(g(x), x)",
            "no rule fits derive(g(x), x)",
        ),
        (
            "rule derive(g(u), x) => 2*derive(u, x); derive(g(x^2))",
            "4*x",
        ),
    ]);
}

#[test]
fn integrates_formulas() {
    assert_formulas(&[
        ("integrate(x^2)", "x^3/3"),
        ("integrate(1/x)", "ln(abs(x))"),
        ("integrate(a*x + b, x)", "a*x^2/2 + b*x"),
        ("integrate(sin(2*x))", "-cos(2*x)/2"),
        ("integrate(x*exp(x^2))", "exp(x^2)/2"),
        ("integrate(x*exp(x))", "x*exp(x) - exp(x)"),
        ("integrate(ln(x))", "x*ln(x) - x"),
        ("integrate(sin(x)/cos(x))", "-ln(abs(cos(x)))"),
        ("integrate(1/(x^2+1))", "atan(x)"),
        ("integrate(0)", "0"),
    ]);
    // Deriving the result gives the formula back.
    for formula in [
        "1/(x^2-4)",
        "(3*x+1)/(x^2+2*x+5)",
        "x^2*sin(x)",
        "x*sqrt(x+1)",
        "cos(x)^2",
        "ln(x)^2",
    ] {
        let text = format!("simplify(derive(integrate({formula})) - {formula})");
        assert_results(&[(&text, "0")]);
    }
    assert_results(&[
        ("integrate(exp(x^2))", "cannot integrate exp(x^2) yet"),
        (
            "integrate(x, 2)",
            "integrate needs an unknown as its second argument",
        ),
        ("integrate(a*x)", "name the variable, like derive(a*x, x)"),
    ]);
}

#[test]
fn multiplies_without_a_sign() {
    assert_formulas(&[
        ("2x", "2*x"),
        ("2x**2", "2*x^2"),
        ("-2x^2", "-2*x^2"),
        ("0.5x", "x/2"),
        ("2x*3y", "6*x*y"),
        ("2x/4", "x/2"),
        ("1/(2x)", "1/(2*x)"),
        ("2(x + 1)^2", "2*(x + 1)^2"),
        ("2(3)", "6"),
        ("2sin(x)", "2*sin(x)"),
        ("x^(2y)", "x^(2*y)"),
        ("integrate(2x**2)", "2*x^3/3"),
    ]);
    assert_results(&[
        ("f(n) = n + 1; 3f(2)", "9"),
        ("2x + 3 == 7", "2*x + 3 == 7"),
        ("if 1 < 2or false 5 end", "5"),
        ("[1, 2, 3][2]", "2"),
    ]);
}

#[test]
fn skips_comments() {
    assert_results(&[
        ("# only a comment", "nothing"),
        ("1 + 1 # with an open ( and a \"", "2"),
        ("[1, # first\n2]", "[1, 2]"),
    ]);
}

#[test]
fn runs_programs() {
    assert_results(&[
        ("n = 3; n = n + 1; n", "4"),
        ("f(n) = n*2; f(21) + f(x)", "2*x + 42"),
        ("function last_square(n)\n  for k in 1..n\n    s = k^2\n  end\n  return s\nend\nlast_square(9)", "81"),
        ("total = 0\nfor k in [1, 2, x]\n  total = total + k\nend\ntotal", "x + 3"),
        ("total = 0\nfor i in 1..3\n  for i in 1..2\n    total = total + i\n  end\nend\ntotal", "9"),
        ("for k in 3..1\n  error(\"never runs\")\nend\n7", "7"),
        ("function find(n)\n  while true\n    if n^2 > 50\n      return n\n    end\n    n = n + 1\n  end\nend\nfind(1)", "8"),
        ("function sign(n)\n  if n > 0\n    1\n  elseif n == 0\n    0\n  else\n    -1\n  end\nend\n[sign(5), sign(0), sign(-5)]", "[1, 0, -1]"),
        ("if 1 == 1 2 else 3 end", "2"),
        ("not (1 == 2) and (false or 2 >= 2)", "true"),
        ("[1, [x, 2]][2][1]", "x"),
        ("append([1], 2)", "[1, 2]"),
        ("length([])", "0"),
        ("[\n  1, # one\n  2\n]", "[1, 2]"),
        ("first = 1; list = 2; first + list", "3"),
        ("function outer(n)\n  add_n(m) = m + n\n  add_n(10)\nend\nouter(5)", "15"),
    ]);
}

#[test]
fn compares_values() {
    assert_results(&[
        ("2*x + 3 == 7", "2*x + 3 == 7"),
        ("x + 1 == 1 + x", "true"),
        ("x + 1 == x", "false"),
        ("x + 1 > x", "true"),
        ("x != 0", "x != 0"),
        ("sqrt(4) == 2", "true"),
        ("(x+1)*(x-1) == 0", "x^2 - 1 == 0"),
        ("[1, 2] == [1, 2]", "true"),
        ("[1, x] == [1, 2]", "[1, x] == [1, 2]"),
        ("[2, x] == [1, 2]", "false"),
        ("is_same(x, y)", "false"),
        ("if x > 2 1 end", "cannot decide if x > 2"),
        ("if 1 2 end", "expected true or false, got 1"),
    ]);
}

#[test]
fn matches_formulas() {
    let describe = "function describe(formula)
        match formula
            0 => \"zero\"
            n if is_number(n) => \"number\"
            u*u => \"never: equal factors merge\"
            sin(u)*cos(u) => \"wrong order\"
            u^-1 => [\"inverse\", u]
            u^n => [\"power\", u, n]
            u + v => [\"sum\", u, v]
            sin(u) => [\"sine\", u]
        end
    end\n";
    let run_describe = |argument: &str| format!("{describe}describe({argument})");
    assert_results(&[
        (&run_describe("0"), "zero"),
        (&run_describe("5"), "number"),
        (&run_describe("1/x"), "[inverse, x]"),
        (&run_describe("x^3"), "[power, x, 3]"),
        (&run_describe("a + b + c"), "[sum, a, b + c]"),
        (&run_describe("sin(2*x)"), "[sine, 2*x]"),
        (&run_describe("x"), "no case of match fits x"),
        (
            "f(u) = u; function h(u)\n match 1\n u => 2\n end\nend",
            "u is a parameter, use another name in the pattern",
        ),
        (
            "rule p(u, u) => \"same\"; rule p(u, v) => \"different\"; [p(x, x), p(x, y)]",
            "[same, different]",
        ),
        ("rule p(u) => 1", "every rule of p must have 2 argument(s)"),
    ]);
}

#[test]
fn explains_mistakes() {
    assert_results(&[
        ("1+", "line 1: expected a value, a name or (, found the end"),
        (
            "x = 1 +\n2",
            "line 1: expected a value, a name or (, found the end of the line",
        ),
        ("(1", "line 1: expected ), found the end"),
        (
            "\n\n1/2x",
            "line 3: this is unclear, use parentheses like a/(2*x) or (a/2)*x",
        ),
        (
            "x^-2y",
            "line 1: this is unclear, use parentheses like a^(2*x) or (a^2)*x",
        ),
        (
            "1/2(x + 1)",
            "line 1: this is unclear, use parentheses like a/(2*x) or (a/2)*x",
        ),
        (
            "1 < 2 < 3",
            "line 1: expected an operator or a new line, found <",
        ),
        ("x y", "line 1: expected an operator or a new line, found y"),
        (
            "2 = 3",
            "line 1: expected x = value or f(x) = value. Write == for an equation, found =",
        ),
        ("while true\n1", "line 2: expected end, found the end"),
        ("end", "line 1: expected a value, a name or (, found end"),
        ("3 $ 4", "line 1: unexpected character $"),
        ("\"abc", "line 1: a \" is never closed"),
        ("missing + 1", "missing is not defined"),
        ("f(n) = n; f(1, 2)", "f expects 1 argument(s), got 2"),
        ("x(1)", "x is not a function"),
        ("sin = 3", "sin is built in, choose another name"),
        ("rule sin(u) => 1", "sin is built in, choose another name"),
        ("return 1", "return only works inside a function"),
        ("[1, 2][3]", "the list has no item 3"),
        ("error(\"stop here\")", "stop here"),
    ]);
}

#[test]
fn asks_for_more_lines() {
    let mut machine = load_math_library();
    for (text, expected) in [
        ("1 + 2", "false"),
        ("function f(x)", "true"),
        ("function f(x)\nif x > 1\nend", "true"),
        ("function f(x)\nif x > 1\nend\nend", "false"),
        ("match x\nu if u > 1 => 2", "true"),
        ("match x\nu if u > 1 => 2\nend", "false"),
        ("rule f(u) if u > 1 => 2", "false"),
        ("[1,", "true"),
        ("end", "false"),
    ] {
        assert_eq!(
            call_with_text(&mut machine, "needs-more-lines", text),
            expected,
            "{text}"
        );
    }
}

#[test]
fn survives_long_texts() {
    let join_terms = |count: usize| {
        (1..=count)
            .map(|power| format!("x^{power}"))
            .collect::<Vec<_>>()
            .join("+")
    };
    assert_results(&[
        (&format!("length([{}])", vec!["x"; 5000].join(",")), "5000"),
        (&format!("{}1{}", "(".repeat(5000), ")".repeat(5000)), "1"),
        (
            &format!("{}x", "-".repeat(5000)),
            "more than 1000 nested expressions",
        ),
        (&vec!["1"; 400].join("+"), "400"),
        (&format!("is_same({0}, {0})", join_terms(200)), "true"),
    ]);
}

#[test]
fn runs_the_tour() {
    let mut machine = load_math_library();
    let tour = std::fs::read_to_string("../examples/tour.math").unwrap();
    assert_eq!(call_with_text(&mut machine, "run-file", &tour), "nothing");
}

#[test]
fn knows_constants() {
    assert_formulas(&[
        ("[e, pi]", "[e, pi]"),
        ("e^x*e^2", "exp(x + 2)"),
        ("ln(e^3) + e^0", "4"),
        ("derive(e^(pi*x))", "pi*exp(pi*x)"),
        ("2pi*x + pi", "2*pi*x + pi"),
        (
            "[sin(pi/6), cos(pi/3), cos(pi/4), sin(-7pi/3)]",
            "[1/2, 1/2, sqrt(2)/2, -sqrt(3)/2]",
        ),
        (
            "[cos(0), cos(pi), cos(5pi/2), sin(6pi/5)]",
            "[1, -1, 0, -sin(pi/5)]",
        ),
        ("[atan(1), atan(-sqrt(3))]", "[pi/4, -pi/3]"),
        ("abs(-2pi*e)", "2*pi*e"),
        ("(x^2 - pi^2)/(x - pi)", "(x^2 - pi^2)/(x - pi)"),
        ("variables(pi*x + e)", "[x]"),
    ]);
    // They are ordinary names, so programs can use them for something else.
    assert_results(&[
        ("e = 3\ne + 1", "4"),
        ("unknown pi\nderive(pi^2, pi)", "2*pi"),
    ]);
}

#[test]
fn writes_latex() {
    for (source, expected) in [
        ("-1/x^2", r"-\frac{1}{x^{2}}"),
        ("e^(2x) + pi", r"e^{2 \, x} + \pi"),
        ("sqrt(x)/2", r"\frac{\sqrt{x}}{2}"),
        ("2*3^x", r"2 \cdot 3^{x}"),
        ("(x + 1)^2", r"\left(x + 1\right)^{2}"),
        ("exp(x)^y", r"\left(e^{x}\right)^{y}"),
        ("sin(x)^2", r"\sin^{2}\left(x\right)"),
        ("ln(abs(x))", r"\ln\left(\left|x\right|\right)"),
        (
            "unknown x_1, alpha, speed\nx_1*alpha*speed",
            r"\alpha \, \mathrm{speed} \, x_{1}",
        ),
        ("x == 2", "x = 2"),
        ("[1, x]", r"\left[1,\; x\right]"),
    ] {
        let mut session = Session::load_library().unwrap();
        let result = session.run_cell(&format!("unknown x, y\n{source}"));
        match result.outputs.last() {
            Some(Output::Formula { latex, .. }) => assert_eq!(latex, expected, "{source}"),
            _ => panic!("{source} shows no formula"),
        }
    }
}

#[test]
fn splits_files_into_cells() {
    let mut session = Session::load_library().unwrap();
    let program = "a = 1\nb = 2\n\n\nfunction f(n)\n  n\n\n  return n\nend\n\nf(1)\n";
    let cells = session.split_into_cells(program);
    assert_eq!(
        cells,
        [
            "a = 1\nb = 2",
            "function f(n)\n  n\n\n  return n\nend",
            "f(1)"
        ]
    );
}

#[test]
fn calculates_with_integers() {
    assert_results(&[
        ("gcd(12, 18)", "6"),
        ("pgcd(12, 18, 30)", "6"),
        ("gcd([12, 18])", "6"),
        ("gcd(-4, 6)", "2"),
        ("gcd(0, 5)", "5"),
        ("lcm(4, 6)", "12"),
        ("ppcm(4, 6, 10)", "60"),
        ("mod(-7, 3)", "2"),
        ("mod(7, 3)", "1"),
        ("quotient(-7, 3)", "-3"),
        ("is_prime(97)", "true"),
        ("is_prime(1)", "false"),
        ("is_prime(91)", "false"),
        ("is_prime(2^61 - 1)", "true"),
        ("is_prime(2^61 + 1)", "false"),
        ("is_prime(2^127 - 1)", "true"),
        ("next_prime(100)", "101"),
        ("next_prime(-5)", "2"),
        ("primes(20)", "[2, 3, 5, 7, 11, 13, 17, 19]"),
        ("primes(1)", "[]"),
        ("factor(360)", "[[2, 3], [3, 2], [5, 1]]"),
        ("factor(1)", "[]"),
        ("factor(2^64 + 1)", "[[274177, 1], [67280421310721, 1]]"),
        ("divisors(12)", "[1, 2, 3, 4, 6, 12]"),
        ("factorial(0)", "1"),
        ("factorial(10)", "3628800"),
        (
            "factorial(50)",
            "30414093201713378043612608166064768844377641568960512000000000000",
        ),
        ("binomial(5, 2)", "10"),
        ("binomial(5, 7)", "0"),
        ("binomial(100, 50)", "100891344545564193334812497256"),
        ("fibonacci(0)", "0"),
        ("fibonacci(10)", "55"),
        ("fibonacci(100)", "354224848179261915075"),
        ("totient(36)", "12"),
        ("totient(1)", "1"),
        ("power_mod(4, 13, 497)", "445"),
        ("power_mod(2, -1, 7)", "4"),
        ("inverse_mod(3, 7)", "5"),
        ("inverse_mod(-3, 7)", "2"),
        ("bezout(240, 46)", "[2, -9, 47]"),
        // 30 digit numbers
        (
            "gcd(123456789012345678901234567890, 987654321098765432109876543210)",
            "9000000000900000000090",
        ),
        ("mod(10^30 + 7, 10^15)", "7"),
        ("pgcd(2*3*5*7*11*13*17*19*23*29, 3*5*7*29*31)", "3045"),
    ]);
}

#[test]
fn explains_integer_errors() {
    assert_results(&[
        ("gcd(x, 4)", "gcd expects integers, got x"),
        ("gcd(1/2, 4)", "gcd expects integers, got 1/2"),
        ("is_prime(a + 1)", "is_prime expects integers, got a + 1"),
        ("mod(5, 0)", "mod cannot divide by 0"),
        ("inverse_mod(2, 4)", "2 has no inverse modulo 4"),
        ("factor(0)", "factor expects a positive integer, got 0"),
        ("factorial(-1)", "factorial expects an integer from 0, got -1"),
    ]);
}

#[test]
fn clears_what_programs_defined() {
    let mut machine = load_math_library();
    for (text, expected) in [
        ("unknown x", "nothing"),
        ("a = 5", "nothing"),
        ("f(n) = n + 1", "nothing"),
        ("i = 3", "nothing"),
        ("f(a) + i", "9"),
        ("clear", "Cleared: variables, functions, unknowns and rules are forgotten"),
        ("i^2", "-1"),
        ("clear()", "Cleared: variables, functions, unknowns and rules are forgotten"),
        ("sin(pi/6)", "1/2"),
        ("clear(a)", "write clear alone, without arguments"),
        ("clear = 2", "clear is built in, choose another name"),
    ] {
        assert_eq!(call_with_text(&mut machine, "run-math", text), expected, "math: {text}");
    }
    for name in ["a", "x", "f(2)"] {
        let result = call_with_text(&mut machine, "run-math", name);
        assert!(result.contains("not defined") || result.contains("undefined"), "{name}: {result}");
    }
}
