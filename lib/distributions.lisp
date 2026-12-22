; Probability distributions as values: (distribution kind parameter...), like
; (distribution normal 0 1). density, cumulative, expectation, variance, quantile,
; probability_between and random_sample work on them. Parameters can hold unknowns.

(load "statistics.lisp")
(load "combinatorics.lisp")
(load "numeric.lisp")
(load "functions.lisp")

(define maximum-binomial-trials 2000)

(define is-distribution (function (value) (is-call-to 'distribution value)))

(define expect-distribution
  (function (name value)
    (if (not (is-distribution value))
        (fail name "needs a distribution, like normal(0, 1), got" (format-math value)))
    value))

(define get-distribution-kind (function (distribution) (get-second distribution)))
(define get-first-parameter (function (distribution) (get-third distribution)))
(define get-second-parameter (function (distribution) (get-item-at distribution 3)))

(define is-discrete-distribution
  (function (distribution)
    (contains-item '(binomial_distribution poisson negative_binomial) (get-distribution-kind distribution))))

; Distributions of other files: (kind density cumulative mean variance quantile draw).
(define registered-distributions '())

(define register-distribution
  (function (kind functions) (set registered-distributions (prepend (prepend kind functions) registered-distributions))))

(define has-registered-functions
  (function (distribution)
    (has-item (function (entry) (= (first entry) (get-distribution-kind distribution))) registered-distributions)))

; position: 1 density, 2 cumulative, 3 mean, 4 variance, 5 quantile, 6 draw
(define get-registered-function
  (function (distribution position)
    (get-item-at
      (first (keep-items (function (entry) (= (first entry) (get-distribution-kind distribution))) registered-distributions))
      position)))

(define format-distribution
  (function (distribution)
    (join-texts (format-value (get-distribution-kind distribution)) "("
      (join-with ", " (map-items (function (value) (format-math (math:simplify value))) (rest (rest distribution)))) ")")))

(define format-latex-distribution
  (function (distribution)
    (join-texts "\\operatorname{"
      (find-text-for (get-distribution-kind distribution)
        (list (list 'binomial_distribution "binomial") (list 'gamma_distribution "gamma")
              (list 'negative_binomial "negative\\ binomial")
              (list (get-distribution-kind distribution) (format-value (get-distribution-kind distribution)))))
      "}\\left("
      (join-with ", " (map-items (function (value) (format-latex (math:simplify value))) (rest (rest distribution)))) "\\right)")))

(register-shown-kind 'distribution format-distribution format-latex-distribution)

; ---- Making distributions ----

(define expect-positive-parameter
  (function (name meaning value)
    (expect-formula value)
    (if (and (is-number value) (<= value 0))
        (fail name (join-texts "needs a " meaning " above 0, got " (format-math value))))
    value))

(document 'normal "Distributions" "normal(mean, deviation)" "The normal distribution (Gauss). deviation is its standard deviation, not its variance."
  '(("mean" "the center")
   ("deviation" "the standard deviation, above 0"))
  "cumulative(normal(100, 15), 100)")

(define math:normal
  (function (mean deviation)
    (list 'distribution 'normal (expect-formula mean) (expect-positive-parameter "normal" "deviation" deviation))))

(document 'uniform "Distributions" "uniform(a, b)" "Every number from a to b is equally likely."
  '(("a" "the lower end")
   ("b" "the upper end, above a"))
  "expectation(uniform(0, 10))")

(define math:uniform
  (function (a b)
    (if (= (is-below (expect-formula a) (expect-formula b)) false)
        (fail "uniform needs a below b, got" (format-math a) "and" (format-math b)))
    (list 'distribution 'uniform a b)))

(document 'exponential "Distributions" "exponential(rate)" "The wait until the next event, when rate events happen per unit of time on average."
  '(("rate" "events per unit of time, above 0"))
  "probability_between(exponential(2), 0, 1)")

(define math:exponential
  (function (rate) (list 'distribution 'exponential (expect-positive-parameter "exponential" "rate" rate))))

(document 'poisson "Distributions" "poisson(rate)" "How many events happen in a unit of time, when rate happen on average."
  '(("rate" "events on average, above 0"))
  "density(poisson(3), 2)")

(define math:poisson
  (function (rate) (list 'distribution 'poisson (expect-positive-parameter "poisson" "rate" rate))))

(document 'binomial_distribution "Distributions" "binomial_distribution(n, p)" "How many of n tries succeed, when each one succeeds with probability p."
  '(("n" "how many tries, up to 2000")
   ("p" "the probability of a success, from 0 to 1"))
  "density(binomial_distribution(10, 1/2), 5)")

(define math:binomial_distribution
  (function (n p)
    (expect-whole-number "binomial_distribution" n maximum-binomial-trials)
    (expect-formula p)
    (if (and (is-number p) (or (< p 0) (> p 1)))
        (fail "binomial_distribution needs a probability from 0 to 1, got" (format-math p)))
    (list 'distribution 'binomial_distribution n p)))

; ---- Density and cumulative ----

; 1 for an exponent of 0, also when value is 0.
(define raise-probability
  (function (value exponent) (if (= exponent 0) 1 (raise value exponent))))

; The probabilities of 0, 1, ... largest, each from the one before. Poisson leaves out exp(-rate).
(define list-discrete-weights
  (function (distribution largest)
    (define is-binomial (= (get-distribution-kind distribution) 'binomial_distribution))
    (define a (get-first-parameter distribution))
    (if is-binomial
        (do
          (define p (get-second-parameter distribution))
          (define choices 1)
          (map-items
            (function (k)
              (if (> k 0) (set choices (/ (* choices (+ (- a k) 1)) k)))
              (multiply choices
                (multiply (raise-probability p k) (raise-probability (subtract 1 p) (- a k)))))
            (count-to (+ 1 (pick-smaller-number largest a)))))
        (do
          (define weight 1)
          (map-items
            (function (k)
              (if (> k 0) (set weight (divide (multiply weight a) k)))
              weight)
            (count-to (+ 1 largest)))))))

(define read-count-argument
  (function (name value)
    (if (not (is-number value))
        (fail name "needs a number here, because this distribution counts whole numbers. Got" (format-math value)))
    (if (> value 2000) (fail name "works up to 2000 for a distribution of whole numbers, got" (format-math value)))
    (floor value)))

(define scale-discrete-probability
  (function (distribution weight)
    (if (= (get-distribution-kind distribution) 'poisson)
        (multiply weight (math:exp (multiply -1 (get-first-parameter distribution))))
        weight)))

(document 'density "Distributions" "density(distribution, x)" "The density at x, as a formula that plot can draw. For whole numbers (binomial, poisson), the probability of exactly x."
  '(("distribution" "like normal(0, 1)")
   ("x" "an unknown or a number"))
  "unknown x; density(normal(0, 1), x)")

(define math:density
  (function (distribution x)
    (define kind (get-distribution-kind (expect-distribution "density" distribution)))
    (define a (get-first-parameter distribution))
    (expect-formula x)
    (if (has-registered-functions distribution)
        (return ((get-registered-function distribution 1) a (get-second-parameter distribution) x)))
    (if (is-discrete-distribution distribution)
        (do
          (define k (read-count-argument "density" x))
          (if (or (< x 0) (not (= k x)) (and (= kind 'binomial_distribution) (> k a))) (return 0))
          (return (scale-discrete-probability distribution (first (reverse-items (list-discrete-weights distribution k)))))))
    (if (= kind 'normal)
        (do
          (define deviation (get-second-parameter distribution))
          (define distance (divide (subtract x a) deviation))
          (return (divide (math:exp (multiply -1/2 (multiply distance distance)))
                          (multiply deviation (math:sqrt (multiply 2 'π)))))))
    (if (= kind 'uniform)
        (do
          (define b (get-second-parameter distribution))
          (define inside
            (if (= (is-above x b) false) (math:step (subtract x a))
                (subtract (math:step (subtract x a)) (math:step (subtract x b)))))
          (return (divide inside (subtract b a)))))
    (multiply (multiply a (math:step x)) (math:exp (multiply (multiply -1 a) x)))))

(document 'cumulative "Distributions" "cumulative(distribution, x)" "The probability of a value up to x, x included."
  '(("distribution" "like normal(0, 1)")
   ("x" "an unknown or a number"))
  "approx(cumulative(normal(0, 1), 1.96))")

(define math:cumulative
  (function (distribution x)
    (define kind (get-distribution-kind (expect-distribution "cumulative" distribution)))
    (if (is-minus-infinity x) (return 0))
    (if (is-infinity x) (return 1))
    (define a (get-first-parameter distribution))
    (expect-formula x)
    (if (has-registered-functions distribution)
        (return ((get-registered-function distribution 2) a (get-second-parameter distribution) x)))
    (if (is-discrete-distribution distribution)
        (do
          (define k (read-count-argument "cumulative" x))
          (if (< k 0) (return 0))
          (if (and (= kind 'binomial_distribution) (>= k a)) (return 1))
          (return (scale-discrete-probability distribution (fold-items add 0 (list-discrete-weights distribution k))))))
    (if (= kind 'normal)
        (return
          (divide (add 1 (build-odd-error-function
                           (divide (subtract x a) (multiply (get-second-parameter distribution) (math:sqrt 2)))))
                  2)))
    (if (= kind 'uniform)
        (do
          (define b (get-second-parameter distribution))
          (return (divide (subtract (math:relu (subtract x a)) (math:relu (subtract x b))) (subtract b a)))))
    (multiply (math:step x) (subtract 1 (math:exp (multiply (multiply -1 a) x))))))

; erf(-u) is -erf(u). This lets probabilities around the mean cancel.
(define build-odd-error-function
  (function (argument)
    (if (and (not (is-call-to '+ argument)) (< (get-second (split-term argument)) 0))
        (multiply -1 (math:erf (multiply -1 argument)))
        (math:erf argument))))

(document 'probability_between "Distributions" "probability_between(distribution, a, b)" "The probability of a value from a to b, both included. a can be -infinity, and b infinity."
  '(("distribution" "like normal(0, 1)")
   ("a" "the lower end")
   ("b" "the upper end"))
  "probability_between(binomial_distribution(10, 1/2), 4, 6)")

(define math:probability_between
  (function (distribution a b)
    (expect-distribution "probability_between" distribution)
    (if (and (is-number a) (is-number b) (> a b)) (fail "probability_between needs a below b, got" (format-math a) "and" (format-math b)))
    (subtract
      (math:cumulative distribution b)
      ; A whole number a counts too, so the part below it stops at a - 1.
      (math:cumulative distribution
        (if (and (is-number a) (is-discrete-distribution distribution)) (- 0 (floor (- 0 a)) 1) a)))))

; ---- Mean, variance and quantiles ----

(document 'expectation "Distributions" "expectation(distribution)" "The mean of a distribution."
  '(("distribution" "like binomial_distribution(10, 1/4)"))
  "expectation(binomial_distribution(10, 1/4))")

(define math:expectation
  (function (distribution)
    (define kind (get-distribution-kind (expect-distribution "expectation" distribution)))
    (define a (get-first-parameter distribution))
    (if (has-registered-functions distribution)
        (return ((get-registered-function distribution 3) a (get-second-parameter distribution))))
    (if (or (= kind 'normal) (= kind 'poisson)) a
    (if (= kind 'exponential) (divide 1 a)
    (if (= kind 'uniform) (divide (add a (get-second-parameter distribution)) 2)
        (multiply a (get-second-parameter distribution)))))))

(define find-distribution-variance
  (function (distribution)
    (define kind (get-distribution-kind distribution))
    (define a (get-first-parameter distribution))
    (if (has-registered-functions distribution)
        (return ((get-registered-function distribution 4) a (get-second-parameter distribution))))
    (if (= kind 'poisson) a
    (if (= kind 'exponential) (divide 1 (multiply a a))
        (do
          (define b (get-second-parameter distribution))
          (if (= kind 'normal) (multiply b b)
          (if (= kind 'uniform) (divide (raise (subtract b a) 2) 12)
              (multiply (multiply a b) (subtract 1 b)))))))))

(define find-distribution-quantile
  (function (distribution p)
    (define kind (get-distribution-kind distribution))
    (define a (get-first-parameter distribution))
    (if (has-registered-functions distribution)
        (return ((get-registered-function distribution 5) a (get-second-parameter distribution) p)))
    (if (= kind 'uniform)
        (return (add a (multiply p (subtract (get-second-parameter distribution) a)))))
    (if (is-discrete-distribution distribution) (return (find-discrete-quantile distribution p)))
    (if (= kind 'exponential)
        (return (if (= p 1) math:infinity (divide (multiply -1 (math:ln (subtract 1 p))) a))))
    (if (= p 0) (return (multiply -1 math:infinity)))
    (if (= p 1) (return math:infinity))
    (if (= p 1/2) (return a))
    (add a (multiply (get-second-parameter distribution) (find-normal-quantile p)))))

; The z with a share p of normal(0, 1) below it, as a decimal. Works on the lower half, where
; small shares keep their digits.
(define find-normal-quantile
  (function (p)
    (if (> p 1/2) (return (- 0 (find-normal-quantile (- 1 p)))))
    (if (< p 1/1000000000000) (fail "quantile of a normal distribution needs a share from 1e-12 to 1 - 1e-12"))
    (define z (make-symbol "z"))
    (find-bracketed-root (subtract (math:cumulative (math:normal 0 1) z) p) z -8 0)))

; The smallest whole number k with cumulative(k) >= p
(define find-discrete-quantile
  (function (distribution p)
    (define shares (list-cumulative-decimals "quantile" distribution))
    (if (and (= p 1) (= (get-distribution-kind distribution) 'poisson)) (return math:infinity))
    (define k 0)
    (while (and (> (count-items shares) 1) (< (first shares) p))
      (set k (+ k 1))
      (set shares (rest shares)))
    k))

(define read-decimal-parameter
  (function (name value)
    (define decimal (approximate-formula value 15))
    (if (not (is-number decimal)) (fail name "needs a distribution without unknowns, got" (format-math value)))
    decimal))

; cumulative(0), cumulative(1)... The binomial list is exact. The one of poisson has decimals, and
; stops where the rest is too small to matter.
(define list-cumulative-decimals
  (function (name distribution)
    (define a (read-decimal-parameter name (get-first-parameter distribution)))
    (define is-poisson (= (get-distribution-kind distribution) 'poisson))
    (if (and is-poisson (> a 500)) (fail name "works on poisson up to a rate of 500, got" (format-math a)))
    (if (not is-poisson) (read-decimal-parameter name (get-second-parameter distribution)))
    (define total 0)
    (define largest (if is-poisson (+ 30 (floor (* 3 a))) a))
    (map-items
      (function (weight) (set total (+ total weight)) total)
      (if is-poisson
          (do
            (define weight (approximate-formula (math:exp (- 0 a)) 15))
            (map-items
              (function (k)
                (if (> k 0) (set weight (/ (* weight a) k)))
                weight)
              (count-to (+ 1 largest))))
          (list-discrete-weights distribution largest)))))

; ---- Random samples ----

(define maximum-sample-size 100000)

(document 'random_sample "Distributions" "random_sample(distribution, n)" "n random values from a distribution, different on each call. Continuous values are decimals."
  '(("distribution" "like normal(0, 1), without unknowns")
   ("n" "how many, from 1 to 100000"))
  "random_sample(poisson(3), 10)")

(define math:random_sample
  (function (distribution n)
    (expect-distribution "random_sample" distribution)
    (if (not (and (is-integer n) (>= n 1) (<= n maximum-sample-size)))
        (fail "random_sample expects 1 to 100000 values, got" (format-math n)))
    (define draws (draw-distribution-floats "random_sample" distribution n))
    ; floats-to-list rounds to 1e-9, which is 0 for the small draws of a skewed distribution.
    (if (and (has-registered-functions distribution) (not (is-discrete-distribution distribution)))
        (build-list (map-items (function (index) (floats-get-decimal draws index 10)) (count-to n)))
        (floats-to-list draws))))

; n random values, as floats
(define draw-distribution-floats
  (function (name distribution n)
    (define kind (get-distribution-kind distribution))
    (define a (read-decimal-parameter name (get-first-parameter distribution)))
    (define b
      (if (contains-item '(exponential poisson) kind) 0 (read-decimal-parameter name (get-second-parameter distribution))))
    (if (has-registered-functions distribution) ((get-registered-function distribution 6) a b n)
    (if (is-discrete-distribution distribution) (draw-counts name distribution n)
    (if (= kind 'normal)
        (floats-map (list '+ a (list '* b 'x)) '(x) (gaussian-floats n nothing))
    (if (= kind 'uniform)
        (floats-map (list '+ a (list '* (- b a) 'x)) '(x) (random-floats n nothing))
        (floats-map (list '* (/ -1 a) '(ln (+ 1 (* -1 x)))) '(x) (random-floats n nothing))))))))

; ---- Counts, by their cumulative shares ----

(define maximum-count 100000)

; cumulative(0), cumulative(1)... as floats, up to where the rest is too small to matter.
(define build-cumulative-shares
  (function (name distribution)
    (define kind (get-distribution-kind distribution))
    (define a (read-decimal-parameter name (get-first-parameter distribution)))
    (define b (if (= kind 'poisson) 0 (read-decimal-parameter name (get-second-parameter distribution))))
    ; Always 0, or always n
    (if (and (= kind 'negative_binomial) (= b 1)) (return (floats 1)))
    (if (and (= kind 'binomial_distribution) (or (= a 0) (= b 0))) (return (floats 1)))
    (if (and (= kind 'binomial_distribution) (= b 1)) (return (floats-join (floats-multiply 0 (floats-range 0 1 a)) (floats 1))))
    (define largest
      (if (= kind 'binomial_distribution) a
          (do
            (define mean (approximate-formula (math:expectation distribution) 15))
            (define spread (approximate-formula (math:sqrt (find-distribution-variance distribution)) 15))
            ; The tail of the negative binomial falls like (1 - p)^k.
            (- 0 (floor (- 0 mean (* 12 spread) 40 (if (= kind 'negative_binomial) (/ 40 b) 0)))))))
    (if (> largest maximum-count) (fail name "works on counts up to about 100000:" (format-math distribution) "goes further"))
    ; Each probability is the one before times a ratio: running sums of logarithms.
    (define ratio
      (if (= kind 'poisson) (list '* a '(^ k -1))
      (if (= kind 'binomial_distribution)
          (list '* (list '+ a 1 '(* -1 k)) '(^ k -1) (/ b (- 1 b)))
          (list '* (list '+ a -1 'k) '(^ k -1) (- 1 b)))))
    (define start
      (if (= kind 'poisson) (- 0 a)
      (if (= kind 'binomial_distribution) (list '* a (list 'ln (- 1 b))) (list '* a (list 'ln b)))))
    (define logarithms
      (floats-add (floats-map start '(k) (floats 0))
        (floats-join (floats 0) (floats-cumsum (floats-map (list 'ln ratio) '(k) (floats-range 1 1 largest))))))
    (floats-cumsum (floats-map '(exp x) '(x) logarithms))))

; The smallest whole number k with cumulative(k) >= p
(define find-position-among-shares
  (function (shares p)
    ; A share that is p up to rounding counts.
    (floats-get (floats-find-positions (floats (- p 1/10000000000000)) shares) 0)))

; Each uniform number picks the first whole number whose cumulative share is above it.
(define draw-counts
  (function (name distribution n)
    (floats-find-positions (random-floats n nothing) (build-cumulative-shares name distribution))))
