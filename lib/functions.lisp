; More functions: tan, asin, acos, sinh, cosh, log, ceil, round, gamma, and infinity.
;
; tan, acos, sinh and cosh are written with sin, cos, asin and exp. So derive, integrate, solve
; and plot know them already, and 1 + tan(x)^2 == 1/cos(x)^2 can be decided.
; asin and gamma stay calls. build-function-call of simplify.lisp sends them here.

(define special-function-names '(asin gamma))

(define build-special-call
  (function (name argument)
    (if (= name 'asin) (build-arcsine argument) (build-gamma argument))))

; ---- Trigonometry ----

(define known-arcsines
  (map-items (function (pair) (list (get-second pair) (build-product (list (first pair) 'π)))) known-sines))

(define build-arcsine
  (function (argument)
    (define found (keep-items (function (pair) (= (first pair) argument)) known-arcsines))
    (if (not (is-empty found)) (get-second (first found))
    (if (and (is-number argument) (> (get-size argument) 1))
        (fail "asin and acos expect a number from -1 to 1, got" (format-math argument))
    (if (< (get-second (split-term argument)) 0)
        (build-product (list -1 (build-arcsine (build-product (list -1 argument)))))
        (list 'asin argument))))))

(define build-cosine-of-arcsine
  (function (argument)
    (build-power (subtract 1 (build-power argument 2)) 1/2)))

(document 'tan "Functions" "tan(x)" "The tangent: sin(x)/cos(x), in radians."
  '(("x" "an angle in radians"))
  "tan(pi/3)")

(define math:tan
  (function (x)
    (define bottom (call-known-function 'cos x))
    (if (= bottom 0) (fail "tan is undefined at" (format-math x)))
    (divide (call-known-function 'sin x) bottom)))

(document 'asin "Functions" "asin(x)" "The arcsine: the angle from -pi/2 to pi/2 whose sine is x."
  '(("x" "a number from -1 to 1, or a formula"))
  "asin(1/2)")

(define math:asin (function (x) (call-known-function 'asin x)))

(document 'acos "Functions" "acos(x)" "The arccosine: the angle from 0 to pi whose cosine is x. It is pi/2 - asin(x)."
  '(("x" "a number from -1 to 1, or a formula"))
  "acos(1/2)")

(define math:acos
  (function (x) (subtract (multiply 1/2 'π) (call-known-function 'asin x))))

(document 'sinh "Functions" "sinh(x)" "The hyperbolic sine: (exp(x) - exp(-x))/2."
  '(("x" "a number or a formula"))
  "sinh(ln(2))")

(define math:sinh
  (function (x)
    (divide (subtract (call-known-function 'exp x) (call-known-function 'exp (multiply -1 x))) 2)))

(document 'cosh "Functions" "cosh(x)" "The hyperbolic cosine: (exp(x) + exp(-x))/2."
  '(("x" "a number or a formula"))
  "cosh(ln(2))")

(define math:cosh
  (function (x)
    (divide (add (call-known-function 'exp x) (call-known-function 'exp (multiply -1 x))) 2)))

; ---- Logarithms ----

(document 'log "Functions" "log(x, base)" "The logarithm in any base, 10 when left out. Exact when it can be. ln is the natural one."
  '(("x" "a positive number or a formula")
   ("base" "a positive number. Optional: 10"))
  "log(1000)")

(define math:log
  (function (x base) (build-logarithm (expect-formula x) (expect-formula base))))

; ---- Rounding ----

(define expect-real-number
  (function (name value)
    (define number (if (is-number value) value (approximate-formula (expect-formula value) 30)))
    (if (not (is-number number)) (fail name "expects a number, got" (format-math value)))
    number))

(document 'ceil "Functions" "ceil(x)" "The smallest integer at least x."
  '(("x" "a number"))
  "ceil(7/2)")

(define math:ceil (function (x) (- (floor (- (expect-real-number "ceil" x))))))

(document 'round "Functions" "round(x)" "The nearest integer. A half goes away from 0: round(5/2) is 3."
  '(("x" "a number"))
  "round(7/3)")

(define math:round
  (function (x)
    (define number (expect-real-number "round" x))
    (if (< number 0) (- (floor (+ (- number) 1/2))) (floor (+ number 1/2)))))

; ---- Gamma ----

(define maximum-gamma-argument 1000)

; gamma(n) is (n - 1)!, and gamma(1/2) is sqrt(pi). The others step down to these by
; gamma(x + 1) = x*gamma(x).
(define build-gamma
  (function (argument)
    (if (not (is-number argument)) (list 'gamma argument)
    (if (and (is-integer argument) (<= argument 0)) (fail "gamma is undefined at" (format-math argument))
    (if (or (is-approximate argument) (not (is-integer (* 2 argument)))
            (> (get-size argument) maximum-gamma-argument))
        (list 'gamma argument)
        (do
          (define result 1)
          (while (> argument 1)
            (set argument (- argument 1))
            (set result (* result argument)))
          (while (< argument 1/2)
            (set result (/ result argument))
            (set argument (+ argument 1)))
          (if (= argument 1) result (build-product (list result (build-power 'π 1/2))))))))))

(document 'gamma "Functions" "gamma(x)" "The gamma function, which extends the factorial: gamma(n + 1) is n!."
  '(("x" "a number or a formula"))
  "gamma(1/2)")

(define math:gamma (function (x) (call-known-function 'gamma x)))

; ---- Infinity ----

(document 'infinity "Constants" "infinity" "A bound without end, for limit, sum, integrate and intervals."
  '()
  "unknown x; limit(1/x, x, infinity)")

(define math:infinity '∞)

(define is-infinity (function (value) (= value '∞)))
(define is-minus-infinity (function (value) (= value '(* -1 ∞))))
(define is-infinite (function (value) (or (is-infinity value) (is-minus-infinity value))))
