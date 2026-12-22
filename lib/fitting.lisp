; The distribution that explains a list of numbers best, by maximum likelihood: the parameters that
; give the data the highest density.

(load "data_values.lisp")
(load "amount_distributions.lisp")

(define fit-digits 8)
(define round-fitted-number (function (value) (approximate-formula value fit-digits)))

(define check-data-above
  (function (name data is-allowed)
    (define lowest (get-smallest-float data))
    (if (or (< lowest 0) (and (= lowest 0) (not is-allowed)))
        (fail name (if is-allowed "needs numbers from 0 up, got" "needs numbers above 0, got")
              (format-math (approximate-formula lowest 6))))))

(define are-whole-floats
  (function (data)
    (= (sum-floats (floats-map '(^ (+ x (* -1 (floor x))) 2) '(x) data)) 0)))

(define check-spread-data
  (function (name data)
    (if (= (get-smallest-float data) (get-largest-float data)) (fail name "needs numbers that are not all equal"))))

; ---- One function per distribution ----

(define find-population-spread
  (function (data)
    (define mean (average-floats data))
    (define square (average-floats (floats-map (list '^ (list '+ 'x (- 0 mean)) 2) '(x) data)))
    (floats-get-decimal (floats-map '(^ x 1/2) '(x) (floats square)) 0 17)))

(define fit-normal
  (function (name data)
    (check-spread-data name data)
    (list (average-floats data) (find-population-spread data))))

(define fit-lognormal
  (function (name data)
    (check-data-above name data false)
    (fit-normal name (floats-map '(ln x) '(x) data))))

(define fit-uniform
  (function (name data)
    (check-spread-data name data)
    (list (get-smallest-float data) (get-largest-float data))))

(define fit-exponential
  (function (name data)
    (check-data-above name data true)
    (if (= (get-largest-float data) 0) (fail name "needs a number above 0"))
    (list (/ 1 (average-floats data)))))

(define expect-count-data
  (function (name data)
    (check-data-above name data true)
    (if (not (are-whole-floats data)) (fail name "needs whole numbers for a distribution of counts"))
    (if (= (get-largest-float data) 0) (fail name "needs a count above 0"))))

(define fit-poisson (function (name data) (do (expect-count-data name data) (list (average-floats data)))))

; The Pareto law starts at the smallest number.
(define fit-pareto
  (function (name data)
    (check-data-above name data false)
    (check-spread-data name data)
    (define smallest (get-smallest-float data))
    (list (/ 1 (average-floats (floats-map (list 'ln (list '* 'x (/ 1 smallest))) '(x) data))) smallest)))

; The zero of a formula of y that rises from below 0 to above it, or falls.
(define find-zero-around-origin
  (function (formula y)
    (define size 2)
    (while (and (have-same-sign (evaluate-finite-formula formula y (- 0 size)) (evaluate-finite-formula formula y size))
                (< size 60))
      (set size (* 2 size)))
    (find-bracketed-root formula y (- 0 size) size)))

; ln(shape) - digamma(shape) is the logarithm of the mean minus the mean of the logarithms.
(define fit-gamma
  (function (name data)
    (check-data-above name data false)
    (check-spread-data name data)
    (define mean (average-floats data))
    (define gap (- 0 (average-floats (floats-map (list 'ln (list '* 'x (/ 1 mean))) '(x) data))))
    (define shape
      (approximate-formula
        (math:exp (find-zero-around-origin (list '+ 'y (list '* -1 '(digamma (exp y))) (- 0 gap)) 'y)) 15))
    (list shape (/ mean shape))))

; Newton's method on the shape. Numbers are divided by the largest first, so powers stay small.
(define fit-weibull
  (function (name data)
    (check-data-above name data false)
    (check-spread-data name data)
    (define largest (get-largest-float data))
    (define logs (floats-map (list 'ln (list '* 'x (/ 1 largest))) '(x) data))
    (define mean-log (average-floats logs))
    (define shape (approximate-formula (/ 13/10 (find-population-spread logs)) 15))
    (define round 0)
    (define change 1)
    (while (and (< round 100) (> (get-size change) (* shape 1/10000000000000)))
      (define powers (floats-map (list 'exp (list '* shape 'x)) '(x) logs))
      (define total (sum-floats powers))
      (define first-share (/ (sum-floats (floats-multiply powers logs)) total))
      (define second-share (/ (sum-floats (floats-multiply powers (floats-multiply logs logs))) total))
      (define distance (- first-share (/ 1 shape) mean-log))
      (define slope (+ (- second-share (* first-share first-share)) (/ 1 (* shape shape))))
      (set change (approximate-formula (/ distance slope) 15))
      (if (>= change shape) (set change (/ shape 2)))
      (set shape (approximate-formula (- shape change) 15))
      (set round (+ round 1)))
    (define mean-power (average-floats (floats-map (list 'exp (list '* shape 'x)) '(x) logs)))
    (list shape (approximate-formula (list '* largest (list '^ mean-power (/ 1 shape))) 15))))

; The mean gives p once r is known, and r is the zero of the slope of the likelihood.
(define fit-negative-binomial
  (function (name data)
    (expect-count-data name data)
    (define mean (average-floats data))
    (define spread (find-population-spread data))
    (if (<= (* spread spread) mean)
        (fail name "finds no negative binomial: these counts spread no more than poisson. Fit poisson instead"))
    (define size (floats-count data))
    (define terms
      (map-items
        (function (pair) (list '* (/ (get-third pair) size) (list 'digamma (list '+ (get-second pair) '(exp y)))))
        (rest (math:frequencies (floats-to-list data)))))
    (define slope
      (prepend '+ (join-lists terms
        (list '(* -1 (digamma (exp y))) 'y (list '* -1 (list 'ln (list '+ mean '(exp y))))))))
    (define r (approximate-formula (math:exp (find-zero-around-origin slope 'y)) 15))
    (list r (/ r (+ r mean)))))

(define distribution-fitters
  (list (list "normal" fit-normal) (list "lognormal" fit-lognormal) (list "uniform" fit-uniform)
        (list "exponential" fit-exponential) (list "gamma_distribution" fit-gamma) (list "weibull" fit-weibull)
        (list "pareto" fit-pareto) (list "poisson" fit-poisson) (list "negative_binomial" fit-negative-binomial)))

(define distribution-functions
  (function ()
    (list (list "normal" math:normal) (list "lognormal" math:lognormal) (list "uniform" math:uniform)
          (list "exponential" math:exponential) (list "gamma_distribution" math:gamma_distribution)
          (list "weibull" math:weibull) (list "pareto" math:pareto) (list "poisson" math:poisson)
          (list "negative_binomial" math:negative_binomial))))

(document 'fit_distribution "Distributions" "fit_distribution(data, kind)" "The distribution of a kind that explains the data best (maximum likelihood). Compare kinds with log_likelihood."
  '(("data" "a list of numbers")
    ("kind" "normal, lognormal, uniform, exponential, gamma_distribution, weibull, pareto, poisson or negative_binomial"))
  "fit_distribution([120, 340, 95, 800, 210], lognormal)")

(define math:fit_distribution
  (function (data kind)
    (define found
      (keep-items (function (pair) (or (= (first pair) kind) (= (get-second pair) kind))) (distribution-functions)))
    (if (is-empty found)
        (fail "fit_distribution needs a kind:" (join-with ", " (map-items first distribution-fitters))))
    (define name (first (first found)))
    (define parameters
      ((find-text-for name distribution-fitters) "fit_distribution" (read-data-floats "fit_distribution" data)))
    (define rounded (map-items round-fitted-number parameters))
    (define maker (get-second (first found)))
    (if (= (count-items rounded) 1) (maker (first rounded)) (maker (first rounded) (get-second rounded)))))

; ---- Likelihood ----

; The logarithm of the density at x, and the numbers where the density is above 0: (formula low high).
(define build-log-density
  (function (kind a b)
    (define half-log-circle (approximate-formula (math:ln (multiply 2 'π)) 17))
    (define build-normal
      (function (x)
        (list '+ (list '* -1/2 (list '^ (list '* (list '+ x (- 0 a)) (/ 1 b)) 2)) (list '* -1 (list 'ln b)) (/ half-log-circle -2))))
    (if (= kind 'normal) (list (build-normal 'x) nothing nothing)
    (if (= kind 'lognormal) (list (list '+ (build-normal '(ln x)) '(* -1 (ln x))) 0 nothing)
    (if (= kind 'uniform) (list (list '+ (list '* -1 (list 'ln (- b a))) '(* 0 x)) a b)
    (if (= kind 'exponential) (list (list '+ (list 'ln a) (list '* (- 0 a) 'x)) 0 nothing)
    (if (= kind 'pareto)
        (list (list '+ (list 'ln a) (list '* a (list 'ln b)) (list '* (- -1 a) '(ln x))) b nothing)
    (if (= kind 'weibull)
        (list (list '+ (list 'ln (/ a b)) (list '* (- a 1) (list 'ln (list '* 'x (/ 1 b))))
                    (list '* -1 (list '^ (list '* 'x (/ 1 b)) a))) 0 nothing)
    (if (= kind 'gamma_distribution)
        (list (list '+ (list '* (- a 1) '(ln x)) (list '* 'x (/ -1 b)) (list '* -1 (list 'ln_gamma a))
                    (list '* (- 0 a) (list 'ln b))) 0 nothing)
    (if (= kind 'poisson)
        (list (list '+ (list '* 'x (list 'ln a)) (- 0 a) '(* -1 (ln_gamma (+ x 1)))) 0 nothing)
    (if (= kind 'negative_binomial)
        (list (list '+ (list 'ln_gamma (list '+ 'x a)) (list '* -1 (list 'ln_gamma a)) '(* -1 (ln_gamma (+ x 1)))
                    (list '* a (list 'ln b)) (list '* 'x (list 'ln (- 1 b)))) 0 nothing)
        ; binomial_distribution
        (list (list '+ (list 'ln_gamma (+ a 1)) '(* -1 (ln_gamma (+ x 1)))
                    (list '* -1 (list 'ln_gamma (list '+ (+ a 1) '(* -1 x))))
                    (list '* 'x (list 'ln b)) (list '* (list '+ a '(* -1 x)) (list 'ln (- 1 b)))) 0 a))))))))))))

(document 'log_likelihood "Distributions" "log_likelihood(distribution, data)" "The sum of the logarithms of the density at each number. Of two distributions, the one with the higher sum explains the data better."
  '(("distribution" "like normal(0, 1), without unknowns")
    ("data" "a list of numbers"))
  "log_likelihood(normal(0, 1), [1/2, -1, 2])")

(define math:log_likelihood
  (function (distribution data)
    (define name "log_likelihood")
    (expect-distribution name distribution)
    (define numbers (read-data-floats name data))
    (define kind (get-distribution-kind distribution))
    (define a (read-decimal-parameter name (get-first-parameter distribution)))
    (define b
      (if (contains-item '(exponential poisson) kind) 0 (read-decimal-parameter name (get-second-parameter distribution))))
    (define parts (build-log-density kind a b))
    (define low (get-second parts))
    (define high (get-third parts))
    (define impossible (multiply -1 math:infinity))
    (if (and (is-discrete-distribution distribution) (not (are-whole-floats numbers))) (return impossible))
    (if (and (not (= low nothing)) (< (get-smallest-float numbers) low)) (return impossible))
    (if (and (not (= high nothing)) (> (get-largest-float numbers) high)) (return impossible))
    (define total (sum-floats (floats-map (first parts) '(x) numbers)))
    (if (= total nothing)
        (fail "the density of" (format-math distribution) "is 0 or infinite at one of the numbers"))
    (approximate-formula total 10)))
