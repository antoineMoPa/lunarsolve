; Distributions of positive amounts that lean to one side (lognormal, gamma, Pareto, Weibull), and
; of counts that spread more than poisson (negative binomial).
;
; Each one registers its functions with distributions.lisp, as a list:
;   (density x) (cumulative x) (mean) (variance) (quantile p) (draw count), after the two parameters

(load "distributions.lisp")
(load "gamma_shares.lisp")

(define build-distribution
  (function (kind first-meaning first-value second-meaning second-value)
    (list 'distribution kind
      (if (= first-meaning nothing) (expect-formula first-value)
          (expect-positive-parameter (format-value kind) first-meaning first-value))
      (expect-positive-parameter (format-value kind) second-meaning second-value))))

; 0 below start, and formula from there up. build computes the formula only where it has a value.
(define build-above
  (function (x start build)
    (define distance (subtract x start))
    (if (and (is-number distance) (<= distance 0)) 0
        (multiply (math:step distance) (build)))))

(define build-tail-quantile
  (function (p lowest build)
    (if (= p 0) lowest (if (= p 1) math:infinity (build (subtract 1 p))))))

; draws uniform numbers in (0, 1], and maps them with a formula of u, a and b
(define map-uniform-draws
  (function (formula a b n)
    (floats-map (math:replace (math:replace formula 'a a) 'b b) '(u) (floats-subtract 1 (random-floats n nothing)))))

; ---- Lognormal ----

(document 'lognormal "Distributions" "lognormal(mu, sigma)" "Amounts whose logarithm is normal(mu, sigma), like incomes or file sizes. The median is exp(mu)."
  '(("mu" "the mean of the logarithm")
    ("sigma" "the standard deviation of the logarithm, above 0"))
  "approx(quantile(lognormal(7, 1), 95/100))")

(define math:lognormal
  (function (mu sigma) (build-distribution 'lognormal nothing mu "sigma" sigma)))

(register-distribution 'lognormal
  (list
    (function (mu sigma x)
      (build-above x 0
        (function () (divide (math:density (math:normal mu sigma) (math:ln x)) x))))
    (function (mu sigma x)
      (build-above x 0
        (function () (math:cumulative (math:normal mu sigma) (math:ln x)))))
    (function (mu sigma) (math:exp (add mu (divide (multiply sigma sigma) 2))))
    (function (mu sigma)
      (define square (multiply sigma sigma))
      (multiply (subtract (math:exp square) 1) (math:exp (add (multiply 2 mu) square))))
    (function (mu sigma p)
      (if (= p 0) 0
          (do
            (define place (find-distribution-quantile (math:normal mu sigma) p))
            (if (is-infinity place) place
            (if (= p 1/2) (math:exp place)
                (approximate-formula (math:exp place) numeric-digits))))))
    (function (mu sigma n)
      (floats-map (list 'exp (list '+ mu (list '* sigma 'x))) '(x) (gaussian-floats n nothing)))))

; ---- Pareto ----

(document 'pareto "Distributions" "pareto(shape, smallest)" "Amounts with rare huge values, like the sizes of cities. The share above x is (smallest/x)^shape."
  '(("shape" "above 0. The lower, the heavier the tail: no mean up to 1, no variance up to 2")
    ("smallest" "where the amounts start, above 0"))
  "quantile(pareto(2, 1000), 99/100)")

(define math:pareto
  (function (shape smallest) (build-distribution 'pareto "shape" shape "smallest value" smallest)))

(register-distribution 'pareto
  (list
    (function (shape smallest x)
      (build-above x smallest
        (function () (divide (multiply shape (raise smallest shape)) (raise x (add shape 1))))))
    (function (shape smallest x)
      (build-above x smallest
        (function () (subtract 1 (raise (divide smallest x) shape)))))
    (function (shape smallest)
      (if (and (is-number shape) (<= shape 1)) math:infinity
          (divide (multiply shape smallest) (subtract shape 1))))
    (function (shape smallest)
      (if (and (is-number shape) (<= shape 2)) math:infinity
          (divide (multiply shape (multiply smallest smallest))
                  (multiply (raise (subtract shape 1) 2) (subtract shape 2)))))
    (function (shape smallest p)
      (build-tail-quantile p smallest
        (function (rest-share) (multiply smallest (raise rest-share (divide -1 shape))))))
    (function (shape smallest n)
      (map-uniform-draws '(* b (^ u (* -1 (^ a -1)))) shape smallest n))))

; ---- Weibull ----

(document 'weibull "Distributions" "weibull(shape, scale)" "How long something lasts. A shape above 1 means it wears out, below 1 that it fails young, and 1 is exponential(1/scale)."
  '(("shape" "above 0")
    ("scale" "the time by which 63% have failed, above 0"))
  "cumulative(weibull(2, 10), 5)")

(define math:weibull
  (function (shape scale) (build-distribution 'weibull "shape" shape "scale" scale)))

; exp(-(x/scale)^shape): the share that lasts longer than x
(define build-weibull-survival
  (function (shape scale x) (math:exp (multiply -1 (raise (divide x scale) shape)))))

(register-distribution 'weibull
  (list
    (function (shape scale x)
      (build-above x 0
        (function ()
          (multiply (multiply (divide shape scale) (raise-probability (divide x scale) (subtract shape 1)))
                    (build-weibull-survival shape scale x)))))
    (function (shape scale x)
      (build-above x 0 (function () (subtract 1 (build-weibull-survival shape scale x)))))
    (function (shape scale) (multiply scale (math:gamma (add 1 (divide 1 shape)))))
    (function (shape scale)
      (multiply (multiply scale scale)
        (subtract (math:gamma (add 1 (divide 2 shape))) (raise (math:gamma (add 1 (divide 1 shape))) 2))))
    (function (shape scale p)
      (build-tail-quantile p 0
        (function (rest-share) (multiply scale (raise (multiply -1 (math:ln rest-share)) (divide 1 shape))))))
    (function (shape scale n)
      (map-uniform-draws '(* b (^ (* -1 (ln u)) (^ a -1))) shape scale n))))

; ---- Gamma ----

(document 'gamma_distribution "Distributions" "gamma_distribution(shape, scale)" "The wait for several events in a row, or any amount that leans to small values. The mean is shape*scale."
  '(("shape" "how many events, above 0. It can be a fraction")
    ("scale" "the mean wait for one event, above 0"))
  "expectation(gamma_distribution(3, 10))")

(define math:gamma_distribution
  (function (shape scale) (build-distribution 'gamma_distribution "shape" shape "scale" scale)))

(register-distribution 'gamma_distribution
  (list
    (function (shape scale x)
      (build-above x 0
        (function ()
          (divide (multiply (raise-probability x (subtract shape 1)) (math:exp (multiply -1 (divide x scale))))
                  (multiply (math:gamma shape) (raise scale shape))))))
    (function (shape scale x)
      (build-above x 0 (function () (math:gamma_share shape (divide x scale)))))
    (function (shape scale) (multiply shape scale))
    (function (shape scale) (multiply shape (multiply scale scale)))
    (function (shape scale p)
      (build-tail-quantile p 0
        (function (rest-share) (multiply scale (find-gamma-quantile shape p)))))
    (function (shape scale n) (floats-multiply scale (gamma-floats n shape nothing)))))

; ---- Negative binomial ----

(document 'negative_binomial "Distributions" "negative_binomial(r, p)" "How many failures come before r successes, when each try succeeds with probability p. Also counts that spread more than poisson."
  '(("r" "how many successes, above 0. It can be a fraction")
    ("p" "the probability of a success, above 0, up to 1"))
  "density(negative_binomial(3, 1/2), 2)")

(define math:negative_binomial
  (function (r p)
    (if (and (is-number p) (> p 1)) (fail "negative_binomial needs a probability up to 1, got" (format-math p)))
    (build-distribution 'negative_binomial "r" r "probability" p)))

; The probabilities of 0, 1, ... largest, divided by p^r.
(define list-negative-binomial-weights
  (function (r p largest)
    (define weight 1)
    (map-items
      (function (k)
        (if (> k 0) (set weight (divide (multiply weight (multiply (add r (- k 1)) (subtract 1 p))) k)))
        weight)
      (count-to (+ 1 largest)))))

(register-distribution 'negative_binomial
  (list
    (function (r p x)
      (define k (read-count-argument "density" x))
      (if (or (< x 0) (not (= k x))) 0
          (multiply (raise p r) (get-last-item (list-negative-binomial-weights r p k)))))
    (function (r p x)
      (define k (read-count-argument "cumulative" x))
      (if (< k 0) 0
          (multiply (raise p r) (fold-items add 0 (list-negative-binomial-weights r p k)))))
    (function (r p) (divide (multiply r (subtract 1 p)) p))
    (function (r p) (divide (multiply r (subtract 1 p)) (multiply p p)))
    (function (r p share)
      (if (= share 1) (if (= p 1) 0 math:infinity)
          (find-position-among-shares (build-cumulative-shares "quantile" (math:negative_binomial r p)) share)))
    (function (r p n) (draw-counts "random_sample" (math:negative_binomial r p) n))))
