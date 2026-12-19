; Exact integer math: gcd, primes, factors, modular arithmetic. Big-integer speed work is native
; (discrete.rs); divisors, binomial, fibonacci and totient are lisp on top of it.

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

(document 'gcd "Integers" "gcd(a, b, ...)" "The greatest common divisor, also of polynomials. pgcd is the same."
  '(("a, b, ..." "two or more integers, or polynomials"))
  "gcd(12, 18, 30)")

(define math:gcd
  (function (arguments)
    (if (has-item has-unknowns arguments)
        (return (fold-items (function (total value) (math:polynomial_gcd total value)) 0 arguments)))
    (define values (check-integers "gcd" (get-variadic-integers "gcd" arguments)))
    (fold-items (function (total value) (discrete-math 'gcd total value)) 0 values)))
(document 'pgcd "Integers" "pgcd(a, b, ...)" "The greatest common divisor, like gcd."
  '(("a, b, ..." "two or more integers"))
  "pgcd(12, 18)")

(define math:pgcd math:gcd)
(document 'lcm "Integers" "lcm(a, b, ...)" "The least common multiple. ppcm is the same."
  '(("a, b, ..." "two or more integers"))
  "lcm(4, 6, 10)")

(define math:lcm
  (function (arguments)
    (define values (check-integers "lcm" (get-variadic-integers "lcm" arguments)))
    (fold-items (function (total value) (discrete-math 'lcm total value)) 1 values)))
(document 'ppcm "Integers" "ppcm(a, b, ...)" "The least common multiple, like lcm."
  '(("a, b, ..." "two or more integers"))
  "ppcm(4, 6)")

(define math:ppcm math:lcm)

(document 'mod "Integers" "mod(a, n)" "The remainder of a divided by n, from 0 to n - 1."
  '(("a" "an integer")
   ("n" "the divisor, an integer"))
  "mod(-7, 3)")

(define math:mod
  (function (a n) (do (check-integers "mod" (list a n)) (discrete-math 'mod a n))))
(document 'quotient "Integers" "quotient(a, n)" "The whole part of a/n, rounded down. Same as a // n."
  '(("a" "an integer")
   ("n" "the divisor, an integer"))
  "quotient(-7, 2)")

(define math:quotient
  (function (a n) (do (check-integers "quotient" (list a n)) (discrete-math 'quotient a n))))
(document 'xor "Integers" "xor(a, b)" "Bitwise exclusive or, on integers of any size."
  '(("a" "an integer")
   ("b" "an integer"))
  "xor(12, 10)")

;; Bits of whole numbers of any size. Negative numbers act as in two's complement: xor(-1, 5) is -6.
(define math:xor
  (function (a b) (do (check-integers "xor" (list a b)) (discrete-math 'xor a b))))
(document 'bitand "Integers" "bitand(a, b)" "Bitwise and."
  '(("a" "an integer")
   ("b" "an integer"))
  "bitand(12, 10)")

(define math:bitand
  (function (a b) (do (check-integers "bitand" (list a b)) (discrete-math 'bitand a b))))
(document 'bitor "Integers" "bitor(a, b)" "Bitwise or."
  '(("a" "an integer")
   ("b" "an integer"))
  "bitor(12, 10)")

(define math:bitor
  (function (a b) (do (check-integers "bitor" (list a b)) (discrete-math 'bitor a b))))
(document 'is_prime "Integers" "is_prime(n)" "True when n is a prime number."
  '(("n" "an integer of any size"))
  "is_prime(2^61 - 1)")

(define math:is_prime
  (function (n) (do (check-integers "is_prime" (list n)) (discrete-math 'is_prime n))))
(document 'next_prime "Integers" "next_prime(n)" "The smallest prime above n."
  '(("n" "an integer"))
  "next_prime(100)")

(define math:next_prime
  (function (n) (do (check-integers "next_prime" (list n)) (discrete-math 'next_prime n))))
(document 'primes "Integers" "primes(n)" "The primes up to n, as a list."
  '(("n" "the largest number to check"))
  "primes(30)")

(define math:primes
  (function (n) (do (check-integers "primes" (list n)) (discrete-math 'primes n))))
(document 'factor "Integers" "factor(n)" "The prime factors of n, as [prime, power] pairs. A polynomial gives [factor, power] pairs."
  '(("n" "an integer or a polynomial"))
  "factor(360)")

; factor(12) -> [[2, 2], [3, 1]]
(define math:factor
  (function (n)
    (if (has-unknowns n) (return (math:factor_polynomial n)))
    (check-integers "factor" (list n))
    (discrete-math 'factor n)))

(define has-unknowns
  (function (value) (and (is-formula value) (not (is-empty (list-variables value))))))
(document 'divisors "Integers" "divisors(n)" "The positive divisors of n, as a list."
  '(("n" "an integer"))
  "divisors(28)")

(define math:divisors
  (function (n) (do (check-integers "divisors" (list n)) (build-list (list-divisors n)))))

; From the prime factors: each divisor picks a power of each prime. Sorted from 1 to n.
(define list-divisors
  (function (n)
    (define divisors (list 1))
    (define pairs (get-list-items (discrete-math 'factor n)))
    (while (not (is-empty pairs))
      (define prime (get-list-items (first pairs)))
      (define base (first prime))
      (define power 1)
      (define grown '())
      (define count 0)
      (while (<= count (get-second prime))
        (set grown (join-lists (map-items (function (divisor) (* divisor power)) divisors) grown))
        (set power (* power base))
        (set count (+ count 1)))
      (if (> (count-items grown) 1000000) (fail n "has too many divisors to list"))
      (set divisors grown)
      (set pairs (rest pairs)))
    (sort-items (function (a b) (< a b)) divisors)))
(document 'factorial "Integers" "factorial(n)" "n! = 1*2*...*n."
  '(("n" "a whole number from 0"))
  "factorial(20)")

(define math:factorial
  (function (n)
    ; n! of an unknown is gamma(n + 1).
    (if (and (is-formula n) (not (is-empty (list-variables n)))) (return (math:gamma (add n 1))))
    (check-integers "factorial" (list n))
    (discrete-math 'factorial n)))
(document 'binomial "Integers" "binomial(n, k)" "The number of ways to pick k items among n."
  '(("n" "how many items")
   ("k" "how many to pick"))
  "binomial(10, 3)")

(define math:binomial
  (function (n k) (do (check-integers "binomial" (list n k)) (compute-binomial n k))))

; C(n, k) = C(n, n-k), so the loop runs over the smaller side. After step i the result is
; C(n - steps + i, i), so each division is exact.
(define compute-binomial
  (function (n k)
    (if (< n 0) (fail "binomial expects n from 0, got" n))
    (if (or (< k 0) (> k n))
        0
        (do
          (define steps (if (< k (- n k)) k (- n k)))
          (if (> steps 100000) (fail "binomial expects a smaller k, got" k))
          (define result 1)
          (define i 1)
          (while (<= i steps)
            (set result (/ (* result (+ (- n steps) i)) i))
            (set i (+ i 1)))
          result))))
(document 'fibonacci "Integers" "fibonacci(n)" "The n-th Fibonacci number: 0, 1, 1, 2, 3, 5..."
  '(("n" "the position, from 0"))
  "fibonacci(50)")

(define math:fibonacci
  (function (n) (do (check-integers "fibonacci" (list n)) (compute-fibonacci n))))

; Fast doubling: F(2k) = F(k)(2F(k+1) - F(k)), F(2k+1) = F(k)^2 + F(k+1)^2, over the bits of n.
(define compute-fibonacci
  (function (n)
    (if (or (< n 0) (> n 1000000)) (fail "fibonacci expects an integer from 0 to 1000000, got" n))
    (define bits '())
    (define rest-n n)
    (while (> rest-n 0)
      (set bits (prepend (discrete-math 'mod rest-n 2) bits))
      (set rest-n (discrete-math 'quotient rest-n 2)))
    (define current 0)
    (define next 1)
    (while (not (is-empty bits))
      (define doubled (* current (- (* 2 next) current)))
      (define squared-sum (+ (* current current) (* next next)))
      (if (= (first bits) 1)
          (do (set current squared-sum) (set next (+ doubled squared-sum)))
          (do (set current doubled) (set next squared-sum)))
      (set bits (rest bits)))
    current))
(document 'totient "Integers" "totient(n)" "Euler's totient: how many numbers from 1 to n share no factor with n."
  '(("n" "a positive integer"))
  "totient(36)")

(define math:totient
  (function (n) (do (check-integers "totient" (list n)) (compute-totient n))))

; n times (1 - 1/p) for each prime p of n.
(define compute-totient
  (function (n)
    (fold-items (function (total pair)
                  (define prime (first (get-list-items pair)))
                  (* (/ total prime) (- prime 1)))
                n (get-list-items (discrete-math 'factor n)))))
(document 'power_mod "Integers" "power_mod(a, b, n)" "a^b mod n, fast even for huge b."
  '(("a" "the base, or a text: its text_to_number")
   ("b" "the exponent, from 0")
   ("n" "the modulus"))
  "power_mod(4, 13, 497)")

(define math:power_mod
  (function (a b n)
    (do (check-integers "power_mod" (if (is-text a) (list b n) (list a b n)))
        (discrete-math 'power_mod a b n))))
(document 'text_to_number "Integers" "text_to_number(text)"
  "The number of a text's UTF-8 bytes, read in base 256. RSA encrypts it."
  '(("text" "any text"))
  "text_to_number(\"Hi\")")

(define math:text_to_number
  (function (text)
    (do (if (not (is-text text)) (fail "text_to_number" "expects a text, got" (format-math text)))
        (discrete-math 'text_to_number text))))
(document 'number_to_text "Integers" "number_to_text(n)"
  "The text whose UTF-8 bytes, read in base 256, give n. Undoes text_to_number."
  '(("n" "an integer from 0"))
  "number_to_text(18537)")

(define math:number_to_text
  (function (n) (do (check-integers "number_to_text" (list n)) (discrete-math 'number_to_text n))))
(document 'inverse_mod "Integers" "inverse_mod(a, n)" "The x with a*x mod n = 1."
  '(("a" "an integer prime with n")
   ("n" "the modulus"))
  "inverse_mod(3, 11)")

(define math:inverse_mod
  (function (a n)
    (do (check-integers "inverse_mod" (list a n)) (discrete-math 'inverse_mod a n))))
(document 'bezout "Integers" "bezout(a, b)" "[g, u, v] with u*a + v*b = g, the gcd."
  '(("a" "an integer")
   ("b" "an integer"))
  "bezout(240, 46)")

; bezout(a, b) -> [g, u, v] with u*a + v*b = g
(define math:bezout
  (function (a b) (do (check-integers "bezout" (list a b)) (discrete-math 'bezout a b))))
