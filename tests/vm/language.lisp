; The lisp VM: numbers, control flow, functions, compile-code and lists. Each case runs on a new machine.
(group "computes exact arithmetic")
(lisp "(+ 1 2)" "3")
(lisp "(- 1 2)" "-1")
(lisp "(* 3 4)" "12")
(lisp "(/ 6 4)" "3/2")
(lisp "(/ 1 -2)" "-1/2")
(lisp "(+ 1 2 3 4)" "10")
(lisp "(- 5)" "-5")
(lisp "(- 10 1 2)" "7")
(lisp "(+ 0.1 0.2)" "3/10")
(lisp "(* 2/4 1)" "1/2")
(lisp "-0.5" "-1/2")
(lisp "(= 1/2 0.5)" "true")
(lisp "(< 1/3 0.34)" "true")

(group "rejects invalid arithmetic")
(lisp "(/ 1 0)" "run error: /: division by zero")
(lisp "(+ 1 true)" "run error: +: expected a number, got true")
(lisp "(< 1 2 3)" "run error: <: expects 2 argument(s), got 3")

(group "runs control flow")
(lisp "(if (< 1 2) 'yes 'no)" "yes")
(lisp "(if false 1)" "nothing")
(lisp "(if 1 2 3)" "run error: expected true or false, got 1")
(lisp "(define i 0) (define sum 0) (while (< i 5) (set i (+ i 1)) (set sum (+ sum i))) sum"
  "15")
(lisp "(do 1 2 3)" "3")
(lisp "(and true (< 2 1) (/ 1 0))" "false")
(lisp "(or false (< 1 2) (/ 1 0))" "true")
(lisp "" "nothing")

(group "calls functions")
(lisp "((function (a b) (+ a b)) 1 2)" "3")
(lisp "(define fib (function (n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))) (fib 15)"
  "610")
(lisp "(define apply (function (f a b) (f a b))) (apply * 6 7)" "42")
(lisp "(define add (function (a) (function (b) (function (c) (+ a b c))))) (((add 1) 2) 3)"
  "6")
(lisp "(define f (function (a) a)) (f)" "run error: f expects 1 argument(s), got 0")
(lisp "(1 2)" "run error: 1 is not a function")
(lisp "(define f (function () (f))) (f)" "run error: more than 100000 nested calls")

(group "returns early")
(lisp "(define f (function (n) (while true (if (> n 3) (return n)) (set n (+ n 1))))) (f 0)"
  "4")
(lisp "(define f (function () (+ 1 (* 2 (return 5))))) (+ 10 (f))" "15")
(lisp "(return 1)" "compile error: return only works inside a function")

(group "compiles code at run time")
(lisp "((compile-code '(define x 4))) ((compile-code '(* x x)))" "16")
(lisp "((compile-code '(define math:f (function (math:n) math:n)))) ((compile-code '(math:f)))"
  "run error: f expects 1 argument(s), got 0")
(lisp "((compile-code 'math:y))" "run error: y is not defined")
(lisp "(compile-code '(if))" "run error: expected (if condition then else)")
(lisp "(define x 1) (define i 0) (while (< i 5000) (set x (list '+ 1 x)) (set i (+ i 1))) (compile-code (list 'function '() x))"
  "run error: more than 1000 nested expressions")
(lisp "(list (floor 7/2) (floor -7/2) (floor 3))" "(3 -4 3)")

(group "handles code as lists")
(lisp "'(/ 1 x)" "(/ 1 x)")
(lisp "(first '(/ 1 x))" "/")
(lisp "(rest '(/ 1 x))" "(1 x)")
(lisp "(prepend '+ (list 1 'x))" "(+ 1 x)")
(lisp "(= '(+ x (* 2 y)) (list '+ 'x '(* 2 y)))" "true")
(lisp "(define x '()) (define i 0) (while (< i 100000) (set x (list x)) (set i (+ i 1))) (set x 1) x"
  "1")
(lisp "(define x '()) (define i 0) (while (< i 100000) (set x (prepend i x)) (set i (+ i 1))) (count-items x)"
  "100000")
(lisp "(first '())" "run error: first: the list is empty")

(group "handles texts")
(lisp "\"a \\\"b\\\" \\\\ \\n\"" "\"a \\\"b\\\" \\\\ \\n\"")
(lisp "(get-character \"1/é\" 2)" "\"é\"")
(lisp "(slice-text \"derive(x)\" 0 6)" "\"derive\"")
(lisp "(slice-text \"abc\" 2 1)" "run error: slice-text: the range is not in the text")
(lisp "(get-character \"abc\" 3)" "run error: get-character: the index is past the end")
(lisp "(get-character \"abc\" 1/2)"
  "run error: get-character: expected a position from 0, got 1/2")
(lisp "(join-texts \"a\" \"\" \"b\")" "\"ab\"")
(lisp "(list (count-items \"é\") (count-items '(1 2)))" "(1 2)")
(lisp "(list (< \"a\" \"b\") (>= \"5\" \"0\"))" "(true true)")
(lisp "(+ (parse-number \"0.5\") 1)" "3/2")
(lisp "(list (make-symbol \"x\") (format-value '(+ 1 x)))" "(x \"(+ 1 x)\")")
(lisp "(list (is-number 1) (is-symbol 'x) (is-text \"x\") (is-list '()) (is-list 1))"
  "(true true true true false)")
(lisp "(list (get-numerator -2/4) (get-denominator -2/4))" "(-1 2)")
(lisp "(fail \"cannot solve\" '(+ 1 x))" "run error: cannot solve (+ 1 x)")
(lisp "(print \"unclosed" "read error: a ( or a \" is never closed")
(lisp "\"\\q\"" "read error at 1:2: unknown escape \\q")
(lisp "(if true (load \"x.lisp\"))"
  "compile error: expected (load \"file.lisp\") at the top level")
(lisp "(load \"missing.lisp\")" "missing.lisp: No such file or directory (os error 2)")

(group "sorts lists")
(lisp "(load \"../lib/lists.lisp\") (sort-items < '(3 1 2 5 4 1 0))" "(0 1 1 2 3 4 5)")
(lisp "(load \"../lib/lists.lisp\") (sort-items < '())" "()")

(group "computes numbers of any size")
(lisp "(define f (function (n) (if (= n 0) 1 (* n (f (- n 1)))))) (f 30)" "265252859812191058636308480000000")
(lisp "(define f (function (n) (if (= n 0) 1 (* n (f (- n 1)))))) (/ (f 200) (f 199))" "200")
(lisp "(+ 9223372036854775807 1)" "9223372036854775808")
(lisp "(- -9223372036854775808)" "9223372036854775808")
(lisp "(- (+ 9223372036854775807 1) 1)" "9223372036854775807")
(lisp "(/ 1 100000000000000000000000000000000000000000)" "1/100000000000000000000000000000000000000000")
(lisp "(= 0.00000000000000000000000000000000000000001 (/ 1 100000000000000000000000000000000000000000))"
  "true")

(group "scopes variables")
(lisp "(define make (function () (define n 0) (function () (set n (+ n 1)) n))) (define a (make)) (define b (make)) (a) (a) (b) (list (a) (b))"
  "(3 2)")
(lisp "(define x 1) (define f (function () (define x 2) x)) (list (f) x)" "(2 1)")
(lisp "(define x 1) ((function () (set x 5))) x" "5")
(lisp "((function (n)
    (define even (function (n) (if (= n 0) true (odd (- n 1)))))
    (define odd (function (n) (if (= n 0) false (even (- n 1)))))
    (even n)) 10)"
  "true")
(lisp "missing" "run error: missing is not defined")
(lisp "(set missing 1)" "run error: missing is not defined")
(lisp "((function () (define y y) y))" "run error: y is not defined")

(group "rejects malformed source")
(lisp "(+ 1" "read error: a ( or a \" is never closed")
(lisp "1\n  )" "read error at 2:3: unexpected )")
(lisp "2x" "read error at 1:1: 2x is not a valid number")
(lisp "1/0" "read error at 1:1: division by zero")
(lisp "()" "compile error: () calls nothing; write '() for an empty list")
(lisp "(define + 1)" "compile error: + is reserved")
(lisp "(function (a a) a)" "compile error: anonymous: parameter a appears twice")
(lisp "(while true)" "compile error: expected (while condition body...)")

(group "keeps globals after an error")
(lisp "(define x 41)")
(lisp "(+ x missing)")
(lisp-here "(+ x 1)" "42")
