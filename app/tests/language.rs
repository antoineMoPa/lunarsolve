use lunarsolve::machine::Machine;

fn evaluate_source(source: &str) -> String {
    match Machine::default().run_source(source) {
        Ok(value) => value.to_string(),
        Err(error) => error.to_string(),
    }
}

fn assert_results(cases: &[(&str, &str)]) {
    for (source, expected) in cases {
        assert_eq!(evaluate_source(source), *expected, "source: {source}");
    }
}

#[test]
fn computes_exact_arithmetic() {
    assert_results(&[
        ("(+ 1 2)", "3"),
        ("(- 1 2)", "-1"),
        ("(* 3 4)", "12"),
        ("(/ 6 4)", "3/2"),
        ("(/ 1 -2)", "-1/2"),
        ("(+ 1 2 3 4)", "10"),
        ("(- 5)", "-5"),
        ("(- 10 1 2)", "7"),
        ("(+ 0.1 0.2)", "3/10"),
        ("(* 2/4 1)", "1/2"),
        ("-0.5", "-1/2"),
        ("(= 1/2 0.5)", "true"),
        ("(< 1/3 0.34)", "true"),
    ]);
}

#[test]
fn computes_numbers_of_any_size() {
    let factorial = "(define f (function (n) (if (= n 0) 1 (* n (f (- n 1))))))";
    assert_results(&[
        (&format!("{factorial} (f 30)"), "265252859812191058636308480000000"),
        (&format!("{factorial} (/ (f 200) (f 199))"), "200"),
        ("(+ 9223372036854775807 1)", "9223372036854775808"),
        ("(- -9223372036854775808)", "9223372036854775808"),
        ("(- (+ 9223372036854775807 1) 1)", "9223372036854775807"),
        ("(/ 1 100000000000000000000000000000000000000000)", "1/100000000000000000000000000000000000000000"),
        ("(= 0.00000000000000000000000000000000000000001 (/ 1 100000000000000000000000000000000000000000))", "true"),
    ]);
}

#[test]
fn rejects_invalid_arithmetic() {
    assert_results(&[
        ("(/ 1 0)", "run error: /: division by zero"),
        ("(+ 1 true)", "run error: +: expected a number, got true"),
        ("(< 1 2 3)", "run error: <: expects 2 argument(s), got 3"),
    ]);
}

#[test]
fn runs_control_flow() {
    assert_results(&[
        ("(if (< 1 2) 'yes 'no)", "yes"),
        ("(if false 1)", "nothing"),
        ("(if 1 2 3)", "run error: expected true or false, got 1"),
        (
            "(define i 0) (define sum 0) (while (< i 5) (set i (+ i 1)) (set sum (+ sum i))) sum",
            "15",
        ),
        ("(do 1 2 3)", "3"),
        ("(and true (< 2 1) (/ 1 0))", "false"),
        ("(or false (< 1 2) (/ 1 0))", "true"),
        ("", "nothing"),
    ]);
}

#[test]
fn calls_functions() {
    assert_results(&[
        ("((function (a b) (+ a b)) 1 2)", "3"),
        (
            "(define fib (function (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))) (fib 15)",
            "610",
        ),
        (
            "(define apply (function (f a b) (f a b))) (apply * 6 7)",
            "42",
        ),
        (
            "(define add (function (a) (function (b) (function (c) (+ a b c))))) (((add 1) 2) 3)",
            "6",
        ),
        (
            "(define f (function (a) a)) (f)",
            "run error: f expects 1 argument(s), got 0",
        ),
        ("(1 2)", "run error: 1 is not a function"),
        (
            "(define f (function () (f))) (f)",
            "run error: more than 100000 nested calls",
        ),
    ]);
}

#[test]
fn returns_early() {
    assert_results(&[
        (
            "(define f (function (n) (while true (if (> n 3) (return n)) (set n (+ n 1))))) (f 0)",
            "4",
        ),
        (
            "(define f (function () (+ 1 (* 2 (return 5))))) (+ 10 (f))",
            "15",
        ),
        (
            "(return 1)",
            "compile error: return only works inside a function",
        ),
    ]);
}

#[test]
fn compiles_code_at_run_time() {
    assert_results(&[
        ("((compile-code '(define x 4))) ((compile-code '(* x x)))", "16"),
        ("((compile-code '(define math:f (function (math:n) math:n)))) ((compile-code '(math:f)))", "run error: f expects 1 argument(s), got 0"),
        ("((compile-code 'math:y))", "run error: y is not defined"),
        ("(compile-code '(if))", "run error: expected (if condition then else)"),
        ("(define x 1) (define i 0) (while (< i 5000) (set x (list '+ 1 x)) (set i (+ i 1))) (compile-code (list 'function '() x))", "run error: more than 1000 nested expressions"),
        ("(list (floor 7/2) (floor -7/2) (floor 3))", "(3 -4 3)"),
    ]);
}

#[test]
fn scopes_variables() {
    let make_counter = "(define make (function () (define n 0) (function () (set n (+ n 1)) n)))";
    assert_results(&[
        (
            &format!(
                "{make_counter} (define a (make)) (define b (make)) (a) (a) (b) (list (a) (b))"
            ),
            "(3 2)",
        ),
        (
            "(define x 1) (define f (function () (define x 2) x)) (list (f) x)",
            "(2 1)",
        ),
        ("(define x 1) ((function () (set x 5))) x", "5"),
        (
            "((function (n)
                (define even (function (n) (if (= n 0) true (odd (- n 1)))))
                (define odd (function (n) (if (= n 0) false (even (- n 1)))))
                (even n)) 10)",
            "true",
        ),
        ("missing", "run error: missing is not defined"),
        ("(set missing 1)", "run error: missing is not defined"),
        (
            "((function () (define y y) y))",
            "run error: y is not defined",
        ),
    ]);
}

#[test]
fn handles_code_as_lists() {
    assert_results(&[
        ("'(/ 1 x)", "(/ 1 x)"),
        ("(first '(/ 1 x))", "/"),
        ("(rest '(/ 1 x))", "(1 x)"),
        ("(prepend '+ (list 1 'x))", "(+ 1 x)"),
        ("(= '(+ x (* 2 y)) (list '+ 'x '(* 2 y)))", "true"),
        ("(define x '()) (define i 0) (while (< i 100000) (set x (list x)) (set i (+ i 1))) (set x 1) x", "1"),
        ("(define x '()) (define i 0) (while (< i 100000) (set x (prepend i x)) (set i (+ i 1))) (count-items x)", "100000"),
        ("(first '())", "run error: first: the list is empty"),
    ]);
}

#[test]
fn rejects_malformed_source() {
    assert_results(&[
        ("(+ 1", "read error: a ( or a \" is never closed"),
        ("1\n  )", "read error at 2:3: unexpected )"),
        ("2x", "read error at 1:1: 2x is not a valid number"),
        ("1/0", "read error at 1:1: division by zero"),
        (
            "()",
            "compile error: () calls nothing; write '() for an empty list",
        ),
        ("(define + 1)", "compile error: + is reserved"),
        (
            "(function (a a) a)",
            "compile error: anonymous: parameter a appears twice",
        ),
        (
            "(while true)",
            "compile error: expected (while condition body...)",
        ),
    ]);
    assert!(evaluate_source(&"(".repeat(100_000)).contains("more than 200 nested expressions"));
    assert_eq!(
        evaluate_source(&format!("{}1{}", "(+ ".repeat(200), ")".repeat(200))),
        "1"
    );
}

#[test]
fn handles_texts() {
    assert_results(&[
        (r#""a \"b\" \\ \n""#, r#""a \"b\" \\ \n""#),
        (r#"(get-character "1/é" 2)"#, r#""é""#),
        (r#"(slice-text "derive(x)" 0 6)"#, r#""derive""#),
        (
            r#"(slice-text "abc" 2 1)"#,
            "run error: slice-text: the range is not in the text",
        ),
        (
            r#"(get-character "abc" 3)"#,
            "run error: get-character: the index is past the end",
        ),
        (
            r#"(get-character "abc" 1/2)"#,
            "run error: get-character: expected a position from 0, got 1/2",
        ),
        (r#"(join-texts "a" "" "b")"#, r#""ab""#),
        (r#"(list (count-items "é") (count-items '(1 2)))"#, "(1 2)"),
        (r#"(list (< "a" "b") (>= "5" "0"))"#, "(true true)"),
        (r#"(+ (parse-number "0.5") 1)"#, "3/2"),
        (
            r#"(list (make-symbol "x") (format-value '(+ 1 x)))"#,
            r#"(x "(+ 1 x)")"#,
        ),
        (
            r#"(list (is-number 1) (is-symbol 'x) (is-text "x") (is-list '()) (is-list 1))"#,
            "(true true true true false)",
        ),
        (
            "(list (get-numerator -2/4) (get-denominator -2/4))",
            "(-1 2)",
        ),
        (
            r#"(fail "cannot solve" '(+ 1 x))"#,
            "run error: cannot solve (+ 1 x)",
        ),
        (
            r#"(print "unclosed"#,
            r#"read error: a ( or a " is never closed"#,
        ),
        (r#""\q""#, r"read error at 1:2: unknown escape \q"),
        (
            "(if true (load \"x.lisp\"))",
            "compile error: expected (load \"file.lisp\") at the top level",
        ),
        (
            "(load \"missing.lisp\")",
            "missing.lisp: No such file or directory (os error 2)",
        ),
    ]);
}

#[test]
fn keeps_globals_after_an_error() {
    lunarsolve::prepare_engine();
    let mut machine = Machine::default();
    machine.run_source("(define x 41)").unwrap();
    machine.run_source("(+ x missing)").unwrap_err();
    assert_eq!(machine.run_source("(+ x 1)").unwrap().to_string(), "42");
}

#[test]
fn sorts_lists() {
    assert_results(&[
        (
            "(load \"../lib/lists.lisp\") (sort-items < '(3 1 2 5 4 1 0))",
            "(0 1 1 2 3 4 5)",
        ),
        ("(load \"../lib/lists.lisp\") (sort-items < '())", "()"),
    ]);
}
