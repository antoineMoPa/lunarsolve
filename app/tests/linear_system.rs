//! The generic linear system kernel (crates/kernels/src/linear_system.rs): dense solves, BDF2 steps
//! of G·x + C·x' = B·u(t), and periodic steady states. No circuit here: a cooling body.

use lunarsolve::machine::Machine;

fn evaluate_lisp(source: &str) -> String {
    lunarsolve::prepare_engine();
    match Machine::default().run_source(source) {
        Ok(value) => value.to_string(),
        Err(error) => error.to_string(),
    }
}

fn read_number(text: &str) -> f64 {
    text.parse().unwrap_or_else(|_| {
        let (top, bottom) = text.split_once('/').unwrap_or_else(|| panic!("not a number: {text}"));
        top.parse::<f64>().unwrap() / bottom.parse::<f64>().unwrap()
    })
}

#[test]
fn solves_dense_systems() {
    assert_eq!(evaluate_lisp("(floats-to-list (solve-linear-system '((2 1) (1 3)) '(3 5)))"), "([] 4/5 7/5)");
    // (1 + i)·z = 2: z = 1 - i.
    assert_eq!(evaluate_lisp("(solve-linear-system '((1)) '(2) '((1)) '(0))"), "((floats 1) (floats -1))");
    assert!(evaluate_lisp("(solve-linear-system '((1 1) (1 1)) '(1 2))").contains("no single solution"));
}

#[test]
fn steps_a_first_order_system_like_one_minus_exp() {
    // x + x' = u, u = 1 from t = 0: x(t) = 1 - e^-t. 101 points 0.05 apart, 20 steps each.
    let source = "(define runs (step-linear-system '((1)) '((1)) '((1)) (list (floats-map 1 't (floats-range 0 0 2000))) 1/400 101 20 '((1))))\n\
        (floats-get (first runs) 100)";
    let at_five = read_number(&evaluate_lisp(source));
    assert!((at_five - (1.0 - (-5.0f64).exp())).abs() < 1e-4, "{at_five}");
}

#[test]
fn finds_a_periodic_steady_state() {
    // x + x' = cos(t): the steady state is cos(t - π/4)/sqrt(2), its peak 1/sqrt(2).
    let source = "(define period (* 2 (approximate-formula 'π 17)))\n\
        (define times (floats-range 0 (/ period 64) 64))\n\
        (floats-max (first (solve-periodic-linear-system '((1)) '((1)) '((1)) (list (floats-map '(cos t) 't times)) period '((1)))))";
    let peak = read_number(&evaluate_lisp(source));
    assert!((peak - 0.5f64.sqrt()).abs() < 1e-3, "{peak}");
}
