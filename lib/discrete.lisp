; Exact integer math: gcd, primes, factors, modular arithmetic. The work is native (discrete.rs),
; these wrappers check that the arguments are integers.

(define check-integers
  (function (name values)
    (define rest-values values)
    (while (not (is-empty rest-values))
      (define value (first rest-values))
      (if (not (is-integer value))
          (fail name "expects integers, got" (format-math value)))
      (set rest-values (rest rest-values)))
    values))

; gcd(a, b, ...) and gcd([a, b, ...]) arrive as one lisp list of arguments.
(define get-variadic-integers
  (function (name arguments)
    (define values
      (if (and (= (count-items arguments) 1) (is-call-to '[] (first arguments)))
          (get-list-items (first arguments))
          arguments))
    (if (is-empty values) (fail name "expects at least 1 integer"))
    values))

(define math:gcd
  (function (arguments)
    (define values (check-integers "gcd" (get-variadic-integers "gcd" arguments)))
    (fold-items (function (total value) (discrete-math 'gcd total value)) 0 values)))
(define math:pgcd math:gcd)
(define math:lcm
  (function (arguments)
    (define values (check-integers "lcm" (get-variadic-integers "lcm" arguments)))
    (fold-items (function (total value) (discrete-math 'lcm total value)) 1 values)))
(define math:ppcm math:lcm)

(define math:mod
  (function (a n) (do (check-integers "mod" (list a n)) (discrete-math 'mod a n))))
(define math:quotient
  (function (a n) (do (check-integers "quotient" (list a n)) (discrete-math 'quotient a n))))
;; Bits of whole numbers of any size. Negative numbers act as in two's complement: xor(-1, 5) is -6.
(define math:xor
  (function (a b) (do (check-integers "xor" (list a b)) (discrete-math 'xor a b))))
(define math:bitand
  (function (a b) (do (check-integers "bitand" (list a b)) (discrete-math 'bitand a b))))
(define math:bitor
  (function (a b) (do (check-integers "bitor" (list a b)) (discrete-math 'bitor a b))))
(define math:is_prime
  (function (n) (do (check-integers "is_prime" (list n)) (discrete-math 'is_prime n))))
(define math:next_prime
  (function (n) (do (check-integers "next_prime" (list n)) (discrete-math 'next_prime n))))
(define math:primes
  (function (n) (do (check-integers "primes" (list n)) (discrete-math 'primes n))))
; factor(12) -> [[2, 2], [3, 1]]
(define math:factor
  (function (n) (do (check-integers "factor" (list n)) (discrete-math 'factor n))))
(define math:divisors
  (function (n) (do (check-integers "divisors" (list n)) (discrete-math 'divisors n))))
(define math:factorial
  (function (n) (do (check-integers "factorial" (list n)) (discrete-math 'factorial n))))
(define math:binomial
  (function (n k) (do (check-integers "binomial" (list n k)) (discrete-math 'binomial n k))))
(define math:fibonacci
  (function (n) (do (check-integers "fibonacci" (list n)) (discrete-math 'fibonacci n))))
(define math:totient
  (function (n) (do (check-integers "totient" (list n)) (discrete-math 'totient n))))
(define math:power_mod
  (function (a b n)
    (do (check-integers "power_mod" (list a b n)) (discrete-math 'power_mod a b n))))
(define math:inverse_mod
  (function (a n)
    (do (check-integers "inverse_mod" (list a n)) (discrete-math 'inverse_mod a n))))
; bezout(a, b) -> [g, u, v] with u*a + v*b = g
(define math:bezout
  (function (a b) (do (check-integers "bezout" (list a b)) (discrete-math 'bezout a b))))
