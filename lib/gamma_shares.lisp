; gamma_share(shape, x), the share of the gamma function below x: the integral of t^(shape - 1)*e^-t
; from 0 to x, divided by the one from 0 to infinity. crates/kernels computes its decimals.

(load "functions.lisp")

; Longer closed forms are harder to read than the call.
(define maximum-written-shape 12)

(document 'gamma_share "Functions" "gamma_share(shape, x)" "The share of the integral behind gamma(shape) that lies below x: from 0 to 1. A whole shape up to 12 gives a formula with exp."
  '(("shape" "a number above 0, or a formula")
    ("x" "a number or a formula"))
  "approx(gamma_share(5/2, 2))")

(define math:gamma_share
  (function (shape x)
    (expect-formula shape)
    (expect-formula x)
    (if (and (is-number shape) (<= shape 0)) (fail "gamma_share needs a shape above 0, got" (format-math shape)))
    (if (and (is-number x) (<= x 0)) (return 0))
    (if (is-infinity x) (return 1))
    (if (and (is-integer shape) (<= shape maximum-written-shape))
        (do
          ; 1 - e^-x*(1 + x + x^2/2 + ... + x^(shape - 1)/(shape - 1)!)
          (define term 1)
          (define total 0)
          (map-items
            (function (k)
              (if (> k 0) (set term (divide (multiply term x) k)))
              (set total (add total term)))
            (count-to shape))
          (return (subtract 1 (multiply (math:exp (multiply -1 x)) total)))))
    (list 'gamma_share shape x)))

(set protected-names (prepend 'gamma_share protected-names))

; The x with that share below it, as a decimal.
(define find-gamma-quantile
  (function (shape p)
    (define size (approximate-formula shape 15))
    (if (not (is-number size)) (fail "quantile needs a distribution without unknowns"))
    ; Small shapes put half of the share as low as 1e-30, so this looks for the logarithm of x.
    (define y (make-symbol "y"))
    (define distance (list '+ (list 'gamma_share size (list 'exp y)) (* -1 p)))
    (define low -1)
    (define high 1)
    (while (> (evaluate-finite-formula distance y low) 0) (set low (* 2 low)))
    (while (< (evaluate-finite-formula distance y high) 0) (set high (* 2 high)))
    (approximate-formula (math:exp (find-bracketed-root distance y low high)) numeric-digits)))
