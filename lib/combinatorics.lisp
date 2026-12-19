; Lists of permutations, combinations and partitions, counting numbers, the Chinese remainder
; theorem and continued fractions. Everything is exact.

(load "discrete.lisp")
(load "matrices.lisp")

; A longer result would fill the page and take seconds.
(define maximum-listed-items 50000)

(define expect-whole-number
  (function (name value largest)
    (if (not (and (is-integer value) (>= value 0) (<= value largest)))
        (fail name (join-texts "expects a whole number from 0 to " (format-value largest) ", got " (format-math value))))
    value))

(define check-listed-count
  (function (name count)
    (if (> count maximum-listed-items)
        (fail (join-texts name " would list " (format-value count) " items, and the limit is "
                          (format-value maximum-listed-items))))))

; ---- Arrangements ----

; Each way to take count items out of items, in the order of the list.
(define list-arrangements
  (function (items count)
    (if (= count 0) (return '(())))
    (define found '())
    (define before '())
    (while (not (is-empty items))
      (define chosen (first items))
      (set items (rest items))
      (define others (join-lists (reverse-items before) items))
      (map-items (function (tail) (set found (prepend (prepend chosen tail) found)))
                 (list-arrangements others (- count 1)))
      (set before (prepend chosen before)))
    (reverse-items found)))

(define list-combinations
  (function (items count)
    (if (= count 0) (return '(())))
    (define found '())
    (while (>= (count-items items) count)
      (define chosen (first items))
      (set items (rest items))
      (map-items (function (tail) (set found (prepend (prepend chosen tail) found)))
                 (list-combinations items (- count 1))))
    (reverse-items found)))

; size*(size - 1)*... with count factors
(define count-arrangements
  (function (size count)
    (define total 1)
    (while (> count 0)
      (set total (* total size))
      (set size (- size 1))
      (set count (- count 1)))
    total))

(document 'permutations "Counting" "permutations(list)" "Every order of the items. For k items at a time, use arrangements(list, k)."
  '(("list" "a list of up to 8 items"))
  "permutations([1, 2, 3])")

(define math:permutations
  (function (items)
    (define values (get-list-items items))
    (check-listed-count "permutations" (discrete-math 'factorial (count-items values)))
    (build-matrix (list-arrangements values (count-items values)))))

(document 'arrangements "Counting" "arrangements(list, k)" "Every way to pick k items when their order matters."
  '(("list" "a list")
   ("k" "how many to pick"))
  "arrangements([1, 2, 3], 2)")

(define math:arrangements
  (function (items k)
    (define values (get-list-items items))
    (expect-whole-number "arrangements" k 1000)
    (check-listed-count "arrangements" (count-arrangements (count-items values) k))
    (build-matrix (list-arrangements values k))))

(document 'combinations "Counting" "combinations(list, k)" "Every way to pick k items when their order does not matter. binomial(n, k) counts them."
  '(("list" "a list")
   ("k" "how many to pick"))
  "combinations([1, 2, 3, 4], 2)")

(define math:combinations
  (function (items k)
    (define values (get-list-items items))
    (expect-whole-number "combinations" k 1000)
    (check-listed-count "combinations" (compute-binomial (count-items values) k))
    (build-matrix (list-combinations values k))))

; ---- Partitions ----

; The ways to write total as a sum of parts, where no part is above largest.
(define list-partitions
  (function (total largest)
    (if (= total 0) (return '(())))
    (define found '())
    (define part (if (< total largest) total largest))
    (while (> part 0)
      (define chosen part)
      (map-items (function (tail) (set found (prepend (prepend chosen tail) found)))
                 (list-partitions (- total part) part))
      (set part (- part 1)))
    (reverse-items found)))

(document 'partitions "Counting" "partitions(n)" "Every way to write n as a sum of positive whole numbers, the largest first."
  '(("n" "a whole number from 0 to 35"))
  "partitions(4)")

(define math:partitions
  (function (n)
    (expect-whole-number "partitions" n 35)
    (build-matrix (list-partitions n n))))

(document 'count_partitions "Counting" "count_partitions(n)" "How many ways there are to write n as a sum of positive whole numbers."
  '(("n" "a whole number from 0 to 2000"))
  "count_partitions(100)")

(define math:count_partitions
  (function (n) (compute-partition-count (expect-whole-number "count_partitions" n 2000))))

; Euler: p(n) = p(n-1) + p(n-2) - p(n-5) - p(n-7) + ..., with the steps k(3k-1)/2 and k(3k+1)/2.
(define compute-partition-count
  (function (n)
    ; Newest first: the first item is p(size - 1).
    (define known '(1))
    (define size 1)
    (while (<= size n)
      (define left known)
      (define position 1)
      (define total 0)
      (define k 1)
      (define sign 1)
      (define step 1)
      (while (<= step size)
        (set left (drop-items (- step position) left))
        (set total (+ total (* sign (first left))))
        (define second-step (+ step k))
        (if (<= second-step size)
            (do (set left (drop-items k left))
                (set total (+ total (* sign (first left))))))
        (set position second-step)
        (set k (+ k 1))
        (set sign (- sign))
        (set step (/ (* k (- (* 3 k) 1)) 2)))
      (set known (prepend total known))
      (set size (+ size 1)))
    (first known)))

; ---- Counting numbers ----

(document 'catalan "Counting" "catalan(n)" "The Catalan number: binomial(2n, n)/(n + 1). It counts balanced brackets, and triangulations of a polygon."
  '(("n" "a whole number from 0 to 10000"))
  "catalan(10)")

(define math:catalan
  (function (n)
    (expect-whole-number "catalan" n 10000)
    (define below (discrete-math 'factorial n))
    (/ (discrete-math 'factorial (* 2 n)) (* below below (+ n 1)))))

(document 'stirling "Counting" "stirling(n, k)" "How many ways there are to share n different items between k groups, none empty (second kind)."
  '(("n" "how many items, up to 1000")
   ("k" "how many groups"))
  "stirling(5, 2)")

; The sum of (-1)^j*binomial(k, j)*(k - j)^n, divided by k!
(define math:stirling
  (function (n k)
    (expect-whole-number "stirling" n 1000)
    (expect-whole-number "stirling" k 1000)
    (if (> k n) (return 0))
    (define total 0)
    (define weight 1)
    (define j 0)
    (while (<= j k)
      (set total (+ total (* weight (if (and (= j k) (= n 0)) 1 (raise-number (- k j) n)))))
      (set weight (/ (* (- weight) (- k j)) (+ j 1)))
      (set j (+ j 1)))
    (/ total (discrete-math 'factorial k))))

(document 'bell "Counting" "bell(n)" "How many ways there are to split n different items into groups."
  '(("n" "a whole number from 0 to 500"))
  "bell(5)")

; The Bell triangle: each row starts with the end of the one before, then adds its neighbors.
(define math:bell
  (function (n)
    (expect-whole-number "bell" n 500)
    (define row '(1))
    (define last 1)
    (while (> n 0)
      (define next (list last))
      (define total last)
      (map-items (function (value) (set total (+ total value)) (set next (prepend total next))) row)
      (set last total)
      (set row (reverse-items next))
      (set n (- n 1)))
    (first row)))

(document 'derangements "Counting" "derangements(n)" "How many orders of n items leave no item at its place."
  '(("n" "a whole number from 0 to 2000"))
  "derangements(5)")

(define math:derangements
  (function (n)
    (expect-whole-number "derangements" n 2000)
    (define total 1)
    (define k 1)
    (define sign -1)
    (while (<= k n)
      (set total (+ (* k total) sign))
      (set sign (- sign))
      (set k (+ k 1)))
    total))

; ---- Remainders ----

(document 'chinese_remainder "Integers" "chinese_remainder(remainders, moduli)" "The smallest x from 0 with x mod moduli[k] = remainders[k] for every k."
  '(("remainders" "a list of integers")
   ("moduli" "a list of positive integers. They can share factors when the remainders agree"))
  "chinese_remainder([2, 3, 2], [3, 5, 7])")

(define math:chinese_remainder
  (function (remainders moduli)
    (define wanted (check-integers "chinese_remainder" (get-list-items remainders)))
    (define sizes (check-integers "chinese_remainder" (get-list-items moduli)))
    (if (not (= (count-items wanted) (count-items sizes)))
        (fail "chinese_remainder needs as many remainders as moduli"))
    (if (has-item (function (size) (< size 1)) sizes) (fail "chinese_remainder needs moduli of 1 or more"))
    (define x 0)
    (define period 1)
    (combine-items
      (function (remainder size)
        ; x + period*t = remainder modulo size
        (define shared (discrete-math 'gcd period size))
        (define gap (- remainder x))
        (if (not (is-integer (/ gap shared)))
            (fail "chinese_remainder has no solution: the remainders disagree modulo" shared))
        (define reduced (/ size shared))
        (define turns
          (if (= reduced 1) 0
              (discrete-math 'mod (* (/ gap shared) (discrete-math 'inverse_mod (/ period shared) reduced)) reduced)))
        (set x (+ x (* period turns)))
        (set period (* period reduced))
        (set x (discrete-math 'mod x period)))
      wanted sizes)
    x))

(document 'legendre_symbol "Integers" "legendre_symbol(a, p)" "1 when a is a square modulo the prime p, -1 when it is not, 0 when p divides a."
  '(("a" "an integer")
   ("p" "an odd prime"))
  "legendre_symbol(2, 7)")

(define math:legendre_symbol
  (function (a p)
    (check-integers "legendre_symbol" (list a p))
    (if (or (< p 3) (not (discrete-math 'is_prime p))) (fail "legendre_symbol needs an odd prime, got" (format-math p)))
    (define power (discrete-math 'power_mod a (/ (- p 1) 2) p))
    (if (= power (- p 1)) -1 power)))

; ---- Continued fractions ----

(document 'continued_fraction "Integers" "continued_fraction(x, n)" "The first n terms a, b, c... of x = a + 1/(b + 1/(c + ...)). A fraction has an end, so its list can be shorter."
  '(("x" "a number, or a formula of numbers like pi, e or sqrt(2)")
   ("n" "how many terms, from 1 to 200"))
  "continued_fraction(pi, 8)")

(define math:continued_fraction
  (function (x n)
    (if (not (and (is-integer n) (>= n 1) (<= n 200)))
        (fail "continued_fraction expects 1 to 200 terms, got" (format-math n)))
    (if (is-number x) (return (build-list (list-shared-terms x x n))))
    ; A term needs about 1 digit of x. Twice as many leave room for large terms.
    (define unit (raise-number 10 (+ 40 (* 2 n))))
    (define value (evaluate-to-fraction (expect-formula x) unit))
    (define margin (/ (if (= value nothing) 0 (+ 1 (get-size value))) (/ unit 10000000000)))
    (if (= value nothing)
        (do
          (set value (approximate-formula x 15))
          (if (not (is-number value)) (fail "continued_fraction needs a real number, got" (format-math x)))
          (set margin (/ (+ 1 (get-size value)) 10000000000000))))
    (define terms (list-shared-terms (- value margin) (+ value margin) n))
    (if (< (count-items terms) n)
        (fail (join-texts "continued_fraction knows only " (format-value (count-items terms))
                          " terms for certain of " (format-math x) ". Ask for fewer terms")))
    (build-list terms)))

; The terms that low and high share, so every number between them too.
(define list-shared-terms
  (function (low high count)
    (define terms '())
    (define is-exact (= low high))
    (while (and (> count 0) (not (= low nothing)))
      (define whole (floor low))
      (if (and (= whole (floor high)) (or is-exact (not (= low whole))))
          (do
            (set terms (prepend whole terms))
            (set count (- count 1))
            (if (= low whole) (set low nothing)
                (do
                  ; 1/x swaps the ends.
                  (define next-low (/ 1 (- high whole)))
                  (set high (/ 1 (- low whole)))
                  (set low next-low))))
          (set low nothing)))
    (reverse-items terms)))

(define round-to-unit (function (value unit) (/ (floor (* value unit)) unit)))

; A fraction within a few units of 1/unit of a formula of numbers, pi, roots and powers of e.
; nothing for other formulas.
(define evaluate-to-fraction
  (function (formula unit)
    (if (is-number formula) (return formula))
    (if (= formula 'π) (return (compute-pi-fraction unit)))
    (if (not (is-list formula)) (return nothing))
    (define operation (first formula))
    (if (not (contains-item '(+ * ^ exp) operation)) (return nothing))
    (define operands (map-items (function (operand) (evaluate-to-fraction operand unit)) (rest formula)))
    (if (contains-item operands nothing) (return nothing))
    (define base (first operands))
    (if (= operation '+) (return (fold-items + 0 operands)))
    (if (= operation '*)
        (return (fold-items (function (total value) (round-to-unit (* total value) unit)) 1 operands)))
    (if (= operation 'exp)
        (return (if (<= (get-size base) 20) (compute-exponential-fraction base unit) nothing)))
    (define exponent (get-second operands))
    (if (or (> (get-size exponent) 100) (= base 0)) (return nothing))
    (if (is-integer exponent) (return (round-to-unit (raise-number base exponent) unit)))
    (if (and (is-integer (* 2 exponent)) (> base 0))
        (round-to-unit (raise-number (compute-root-fraction base unit) (* 2 exponent)) unit)
        nothing)))

; Newton's method on whole numbers, from above: the root of value*unit^2, rounded down.
(define compute-root-fraction
  (function (value unit)
    (define square (floor (* value unit unit)))
    (define root (+ 1 square))
    (define next (if (> value 1) (* unit (+ 1 (floor value))) unit))
    (while (< next root)
      (set root next)
      (set next (floor (/ (+ root (floor (/ square root))) 2))))
    (/ root unit)))

(define compute-exponential-fraction
  (function (exponent unit)
    (define fine (* unit 10000000000))
    (define total 0)
    (define term 1)
    (define k 0)
    (while (> (get-size term) (/ 2 fine))
      (set total (+ total term))
      (set k (+ k 1))
      (set term (round-to-unit (/ (* term exponent) k) fine)))
    total))

; Machin: pi = 16*atan(1/5) - 4*atan(1/239)
(define compute-pi-fraction
  (function (unit)
    (- (* 16 (compute-arctangent-fraction 5 unit)) (* 4 (compute-arctangent-fraction 239 unit)))))

; atan(1/inverse)
(define compute-arctangent-fraction
  (function (inverse unit)
    (define total 0)
    (define power (/ 1 inverse))
    (define k 1)
    (while (> (get-size power) (/ 2 unit))
      (set total (+ total (/ (floor (* (/ power k) unit)) unit)))
      (set power (round-to-unit (/ power (- (* inverse inverse))) unit))
      (set k (+ k 2)))
    total))

(document 'convergents "Integers" "convergents(list)" "The fractions that a continued fraction passes through. Each one is the best for its size."
  '(("list" "the terms, like continued_fraction(pi, 5)"))
  "convergents(continued_fraction(pi, 4))")

(define math:convergents
  (function (terms)
    (define values (check-integers "convergents" (get-list-items terms)))
    (if (has-item (function (term) (< term 1)) (if (is-empty values) '() (rest values)))
        (fail "convergents needs terms of 1 or more after the first one"))
    (define top 1) (define bottom 0)
    (define old-top 0) (define old-bottom 1)
    (build-list
      (map-items
        (function (term)
          (define next-top (+ (* term top) old-top))
          (define next-bottom (+ (* term bottom) old-bottom))
          (set old-top top) (set old-bottom bottom)
          (set top next-top) (set bottom next-bottom)
          (/ top bottom))
        values))))
