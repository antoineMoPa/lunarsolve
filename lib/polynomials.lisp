; Factors polynomials over the rationals, and finds common factors, quotients and discriminants.
;
; factor_polynomial works in these steps:
;   1. The formula becomes a sparse polynomial of elimination.lisp. Repeated factors are dropped.
;   2. Several unknowns become one: x, y -> z, z^D, with D above the degree of x (Kronecker).
;   3. The polynomial of one unknown is factored modulo one large prime (Cantor and Zassenhaus).
;      The prime is larger than twice every possible coefficient, so no lifting is needed.
;   4. Products of these factors that divide the polynomial exactly are its true factors.
;
; A dense polynomial is the list of its coefficients, the highest power first: x^2 - 1 is (1 0 -1).

(load "geometry_proofs.lisp")

(define maximum-factored-degree 60)
; Step 4 tries at most this many products.
(define maximum-tried-products 10000)

; ---- Dense polynomials modulo a prime ----

(define drop-zero-numbers
  (function (coefficients)
    (while (and (> (count-items coefficients) 0) (= (first coefficients) 0))
      (set coefficients (rest coefficients)))
    coefficients))

(define reduce-coefficients-modulo
  (function (coefficients prime)
    (drop-zero-numbers
      (map-items (function (number) (discrete-math 'mod number prime)) coefficients))))

(define make-monic-modulo
  (function (coefficients prime)
    (if (or (is-empty coefficients) (= (first coefficients) 1)) coefficients
        (do
          (define factor (discrete-math 'inverse_mod (first coefficients) prime))
          (map-items (function (number) (discrete-math 'mod (* number factor) prime)) coefficients)))))

; (quotient remainder) of a division by a monic polynomial.
(define divide-dense-modulo
  (function (dividend divisor prime)
    (define steps (- (count-items dividend) (count-items divisor)))
    (define quotient '())
    (while (>= steps 0)
      (define lead (first dividend))
      (set quotient (prepend lead quotient))
      (set dividend (rest dividend))
      (if (not (= lead 0))
          (do
            (define changed '())
            (define others (rest divisor))
            (while (> (count-items others) 0)
              (set changed (prepend (discrete-math 'mod (- (first dividend) (* lead (first others))) prime) changed))
              (set dividend (rest dividend))
              (set others (rest others)))
            (while (> (count-items changed) 0)
              (set dividend (prepend (first changed) dividend))
              (set changed (rest changed)))))
      (set steps (- steps 1)))
    (list (reverse-items quotient) (drop-zero-numbers dividend))))

(define find-dense-gcd-modulo
  (function (left right prime)
    (while (> (count-items right) 0)
      (define divisor (make-monic-modulo right prime))
      (define remainder (get-second (divide-dense-modulo left divisor prime)))
      (set left divisor)
      (set right remainder))
    (make-monic-modulo left prime)))

(define multiply-dense-polynomials
  (function (left right)
    (define product '())
    ; Horner's rule: product*x + coefficient*right.
    (while (> (count-items left) 0)
      (set product (add-scaled-dense (join-lists product '(0)) (first left) right))
      (set left (rest left)))
    product))

; left + number*right. right is at least as long as left, or the spare first items of left stay.
(define add-scaled-dense
  (function (left number right)
    (define a (reverse-items left))
    (define b (reverse-items right))
    (define sum '())
    (while (or (> (count-items a) 0) (> (count-items b) 0))
      (define x (if (> (count-items a) 0) (first a) 0))
      (define y (if (> (count-items b) 0) (first b) 0))
      (set sum (prepend (+ x (* number y)) sum))
      (if (> (count-items a) 0) (set a (rest a)))
      (if (> (count-items b) 0) (set b (rest b))))
    sum))

; left*right modulo a monic polynomial and a prime.
(define multiply-dense-modulo
  (function (left right divisor prime)
    (get-second (divide-dense-modulo
      (reduce-coefficients-modulo (multiply-dense-polynomials left right) prime) divisor prime))))

(define list-binary-digits
  (function (number)
    (define digits '())
    (while (> number 0)
      (set digits (prepend (discrete-math 'mod number 2) digits))
      (set number (discrete-math 'quotient number 2)))
    digits))

(define raise-dense-modulo
  (function (base exponent divisor prime)
    (define power '(1))
    (map-items
      (function (digit)
        (set power (multiply-dense-modulo power power divisor prime))
        (if (= digit 1) (set power (multiply-dense-modulo power base divisor prime))))
      (list-binary-digits exponent))
    power))

(define subtract-dense-modulo
  (function (left right prime)
    (reduce-coefficients-modulo (add-scaled-dense left -1 right) prime)))

; ---- Factors modulo a prime ----

; The (product degree) pairs of a monic polynomial: each product holds its factors of one degree.
(define split-by-degree-modulo
  (function (polynomial prime)
    (define pairs '())
    (define degree 1)
    (define power '(1 0))
    (while (<= (* 2 degree) (- (count-items polynomial) 1))
      (set power (raise-dense-modulo power prime polynomial prime))
      (define shared (find-dense-gcd-modulo polynomial (subtract-dense-modulo power '(1 0) prime) prime))
      (if (> (count-items shared) 1)
          (do
            (set pairs (prepend (list shared degree) pairs))
            (set polynomial (first (divide-dense-modulo polynomial shared prime)))
            (if (> (count-items polynomial) 1)
                (set power (get-second (divide-dense-modulo power polynomial prime))))))
      (set degree (+ degree 1)))
    (if (> (count-items polynomial) 1)
        (prepend (list polynomial (- (count-items polynomial) 1)) pairs)
        pairs)))

; The factors of a product of factors that all have this degree. x + shift tells them apart.
(define split-equal-degrees-modulo
  (function (polynomial degree prime shift)
    (if (= (- (count-items polynomial) 1) degree) (return (list polynomial)))
    (define exponent (/ (- (raise-number prime degree) 1) 2))
    (define found nothing)
    (while (= found nothing)
      (define power (raise-dense-modulo (list 1 shift) exponent polynomial prime))
      (define shared (find-dense-gcd-modulo polynomial (subtract-dense-modulo power '(1) prime) prime))
      (if (and (> (count-items shared) 1) (< (count-items shared) (count-items polynomial)))
          (set found shared))
      (set shift (+ shift 1)))
    (join-lists
      (split-equal-degrees-modulo found degree prime shift)
      (split-equal-degrees-modulo (first (divide-dense-modulo polynomial found prime)) degree prime shift))))

(define split-all-degrees-modulo
  (function (pairs prime)
    (fold-items
      (function (factors pair)
        (join-lists factors (split-equal-degrees-modulo (first pair) (get-second pair) prime 1)))
      '() pairs)))

(define count-modular-factors
  (function (pairs)
    (fold-items (function (total pair) (+ total (/ (- (count-items (first pair)) 1) (get-second pair)))) 0 pairs)))

; Few factors modulo the prime leave few products to try. (pairs prime) of the best of some primes.
(define enough-tried-primes 5)
(define few-modular-factors 6)

(define choose-best-splitting
  (function (dense distinct)
    (define best nothing)
    (define tried 0)
    (define prime 1)
    (while (and (< tried enough-tried-primes)
                (or (= best nothing) (> (count-modular-factors (first best)) few-modular-factors)))
      (set prime (choose-factoring-prime dense distinct prime))
      (define monic (make-monic-modulo (reduce-coefficients-modulo distinct prime) prime))
      (define pairs (split-by-degree-modulo monic prime))
      (if (or (= best nothing) (< (count-modular-factors pairs) (count-modular-factors (first best))))
          (set best (list pairs prime)))
      (set tried (+ tried 1)))
    best))

; ---- Choosing the prime ----

(define derive-dense-polynomial
  (function (polynomial)
    (define power (count-items polynomial))
    (take-items (- (count-items polynomial) 1)
      (map-items (function (number) (set power (- power 1)) (* number power)) polynomial))))

; The next prime above previous that is large enough.
; Mignotte: a factor of degree n or less has no coefficient above 2^n times the size of all.
(define choose-factoring-prime
  (function (polynomial distinct previous)
    (define size (fold-items (function (total number) (+ total (get-size number))) 0 polynomial))
    (define bound (* 2 (get-size (first polynomial)) size (raise-number 2 (- (count-items polynomial) 1))))
    (define prime (discrete-math 'next_prime (pick-larger-number bound previous)))
    (define slope (derive-dense-polynomial distinct))
    ; A repeated factor modulo the prime would hide the true factors.
    (while (> (count-items (find-dense-gcd-modulo
                (reduce-coefficients-modulo distinct prime) (reduce-coefficients-modulo slope prime) prime)) 1)
      (set prime (discrete-math 'next_prime prime)))
    prime))

(define lift-from-modulo
  (function (coefficients prime)
    (map-items (function (number) (if (> (* 2 number) prime) (- number prime) number)) coefficients)))

; Whole coefficients that share no factor, the first one above 0.
(define make-dense-primitive
  (function (dense)
    (define top (fold-items (function (total number) (discrete-math 'gcd total (get-numerator number))) 0 dense))
    (define bottom (fold-items (function (total number) (discrete-math 'lcm total (get-denominator number))) 1 dense))
    (define scale (/ (if (< (first dense) 0) (- bottom) bottom) top))
    (map-items (function (number) (* number scale)) dense)))

; The common factor modulo a large prime has at least the degree of the true one. So when it
; divides both polynomials exactly, it is the true one. Neither polynomial is 0.
(define find-dense-gcd
  (function (left right)
    (set left (make-dense-primitive left))
    (set right (make-dense-primitive right))
    (define prime (choose-factoring-prime left '(1 0) 1))
    (define found nothing)
    (while (= found nothing)
      (define shared
        (find-dense-gcd-modulo (reduce-coefficients-modulo left prime) (reduce-coefficients-modulo right prime) prime))
      (define candidate
        (make-dense-primitive
          (lift-from-modulo
            (map-items (function (number) (discrete-math 'mod (* number (first left)) prime)) shared) prime)))
      (if (and (is-empty (get-second (divide-dense-exactly left candidate)))
               (is-empty (get-second (divide-dense-exactly right candidate))))
          (set found candidate)
          (set prime (discrete-math 'next_prime prime))))
    found))

; ---- From sparse to dense and back ----

; An axis is (weight base): the weight of a name, and a number above its degree.
(define list-axes
  (function (polynomials)
    (define axes '())
    (map-items
      (function (entry)
        (define weight (get-second entry))
        (define degree
          (fold-items (function (top polynomial) (pick-larger-number top (measure-name-degree polynomial weight)))
                      0 polynomials))
        (if (> degree 0) (set axes (prepend (list weight (+ degree 1)) axes))))
      polynomial-names)
    axes))

; The exponent of z for the term of key. With bases 3 and 4, x^a*y^b is z^(a + 3b).
(define pack-key
  (function (key axes)
    (define total 0)
    (define scale 1)
    (map-items
      (function (axis)
        (set total (+ total (* scale (get-exponent key (first axis)))))
        (set scale (* scale (get-second axis))))
      axes)
    total))

(define unpack-key
  (function (exponent axes)
    (define key 0)
    (map-items
      (function (axis)
        (set key (+ key (* (first axis) (discrete-math 'mod exponent (get-second axis)))))
        (set exponent (discrete-math 'quotient exponent (get-second axis))))
      axes)
    key))

(define convert-sparse-to-dense
  (function (polynomial axes)
    (define pairs
      (sort-items (function (a b) (< (first a) (first b)))
        (map-items (function (term) (list (pack-key (first term) axes) (get-second term)))
                   (rest polynomial))))
    (define dense '())
    (define power 0)
    (map-items
      (function (pair)
        (while (< power (first pair))
          (set dense (prepend 0 dense))
          (set power (+ power 1)))
        (set dense (prepend (get-second pair) dense))
        (set power (+ power 1)))
      pairs)
    dense))

(define convert-dense-to-sparse
  (function (dense axes)
    (define power (count-items dense))
    (define terms '())
    (map-items
      (function (number)
        (set power (- power 1))
        (if (not (= number 0))
            (set terms (prepend (list (unpack-key power axes) number) terms))))
      dense)
    (define sorted (prepend 0 (sort-items (function (a b) (> (first a) (first b))) terms)))
    (prepend (measure-degree sorted) (rest sorted))))

; ---- True factors ----

; The product of lead and the chosen factors, with coefficients from -prime/2 to prime/2.
(define multiply-chosen-factors
  (function (chosen lead prime)
    (lift-from-modulo
      (reduce-coefficients-modulo
        (fold-items
          (function (product factor)
            (reduce-coefficients-modulo (multiply-dense-polynomials product factor) prime))
          (list lead) chosen)
        prime)
      prime)))

(define tried-products 0)

; Calls accept on each choice of count items, until it returns something else than nothing.
(define find-accepted-choice
  (function (items count chosen accept)
    (if (= count 0) (return (accept chosen)))
    (define found nothing)
    (while (and (= found nothing) (>= (count-items items) count))
      (set found (find-accepted-choice (rest items) (- count 1) (prepend (first items) chosen) accept))
      (set items (rest items)))
    found))

; The irreducible factors of a primitive polynomial without repeated factors. A product of more
; than half of the pieces needs no try: the pieces it leaves out would make a factor first.
(define factor-square-free-polynomial
  (function (polynomial)
    (define axes (list-axes (list polynomial)))
    (if (is-empty axes) (return '()))
    (if (and (> (count-items axes) 1) (is-homogeneous polynomial))
        (return (factor-homogeneous-polynomial polynomial (first (first axes)))))
    (define top-key
      (fold-items (function (top term) (pick-larger-number top (pack-key (first term) axes))) 0 (rest polynomial)))
    (if (> top-key maximum-factored-degree)
        (fail (join-texts "factor_polynomial works up to degree " (format-value maximum-factored-degree)
                          ". With several unknowns, the degrees multiply: this one counts as degree " (format-value top-key))))
    (define dense (convert-sparse-to-dense polynomial axes))
    ; With several unknowns, the dense polynomial can have repeated factors or a content of z.
    (define pieces (list-dense-pieces dense))
    (define prime (get-second pieces))
    (define lead (first dense))
    (define factors '())
    (define left (first pieces))
    (define size 1)
    (set tried-products 0)
    (while (<= size (count-items left))
      (define found
        (if (> (* 2 size) (count-items left)) (list left polynomial)
            (find-accepted-choice left size '()
              (function (chosen)
                (set tried-products (+ tried-products 1))
                (set polynomial-work 0)
                (if (> tried-products maximum-tried-products)
                    (fail "factor_polynomial: this polynomial has too many factors modulo a prime to combine"))
                (define candidate
                  (make-primitive (convert-dense-to-sparse (multiply-chosen-factors chosen lead prime) axes)))
                (define quotient (if (is-constant candidate) nothing (divide-exactly polynomial candidate)))
                (if (= quotient nothing) nothing (list chosen candidate quotient))))))
      (if (= found nothing) (set size (+ size 1))
          (do
            (set factors (prepend (get-second found) factors))
            (if (= (count-items found) 2) (set left '())
                (do
                  (set polynomial (make-primitive (get-third found)))
                  (set left (fold-items remove-first-equal-item left (first found))))))))
    factors))

; ---- Homogeneous polynomials ----
; Every term of x^3 + y^3 has the total degree 3. Such a polynomial keeps its factors with y = 1.

(define measure-key-degree
  (function (key)
    (fold-items (function (total entry) (+ total (get-exponent key (get-second entry)))) 0 polynomial-names)))

(define is-homogeneous
  (function (polynomial)
    (define degree (measure-key-degree (first (get-second polynomial))))
    (not (has-item (function (term) (not (= (measure-key-degree (first term)) degree))) (rest polynomial)))))

(define factor-homogeneous-polynomial
  (function (polynomial weight)
    (define name-itself (list 1 (list weight 1)))
    (define quotient (divide-exactly polynomial name-itself))
    (define flat
      (sort-items (function (a b) (> (first a) (first b)))
        (map-items
          (function (term) (list (- (first term) (* weight (get-exponent (first term) weight))) (get-second term)))
          (rest polynomial))))
    (define factors
      (map-items
        (function (factor) (restore-homogeneous-name factor weight))
        (factor-square-free-polynomial (make-primitive (prepend (first polynomial) flat)))))
    (if (= quotient nothing) factors (prepend name-itself factors))))

(define restore-homogeneous-name
  (function (polynomial weight)
    (define degree
      (fold-items (function (top term) (pick-larger-number top (measure-key-degree (first term)))) 0 (rest polynomial)))
    (prepend degree
      (sort-items (function (a b) (> (first a) (first b)))
        (map-items
          (function (term)
            (list (+ (first term) (* weight (- degree (measure-key-degree (first term))))) (get-second term)))
          (rest polynomial))))))

(define remove-first-equal-item
  (function (items removed)
    (define kept '())
    (while (not (= (first items) removed))
      (set kept (prepend (first items) kept))
      (set items (rest items)))
    (join-lists (reverse-items kept) (rest items))))

; (factors prime): the factors of a dense polynomial modulo the prime, repeated ones repeated.
(define list-dense-pieces
  (function (dense)
    (define distinct (first (divide-dense-exactly dense (find-dense-gcd dense (derive-dense-polynomial dense)))))
    (define splitting (choose-best-splitting dense distinct))
    (define prime (get-second splitting))
    (define left (make-monic-modulo (reduce-coefficients-modulo dense prime) prime))
    (define factors '())
    (map-items
      (function (factor)
        (define division (divide-dense-modulo left factor prime))
        (while (is-empty (get-second division))
          (set factors (prepend factor factors))
          (set left (first division))
          (set division (divide-dense-modulo left factor prime))))
      (split-all-degrees-modulo (first splitting) prime))
    (list factors prime)))

; ---- Reading arguments ----

; The sparse polynomial of a formula. Fails for 1/x, sqrt(x), sin(x), i or a decimal.
(define read-exact-polynomial
  (function (name formula)
    (if (or (not (is-formula formula)) (contains-approximate-number formula))
        (fail name "needs a polynomial with exact numbers, got" (format-math formula)))
    (define fraction (reduce-fraction (convert-formula-to-fraction formula)))
    (if (or (not (is-empty (get-second fraction)))
            (has-item (function (entry) (not (is-unknown (first entry)))) (list-polynomial-names (first fraction))))
        (fail name "needs a polynomial with exact numbers, like x^2 - 1, got" (format-math formula)))
    (first fraction)))

(define contains-approximate-number
  (function (formula)
    (if (is-list formula) (has-item contains-approximate-number (rest formula))
        (is-approximate formula))))

(define read-exact-polynomials
  (function (name formulas)
    (map-items (function (formula) (if (not (is-formula formula)) (fail name "needs polynomials, got" (format-math formula)))) formulas)
    (start-polynomials formulas)
    (map-items (function (formula) (read-exact-polynomial name formula)) formulas)))

; ---- Factoring ----

(document 'factor_polynomial "Polynomials" "factor_polynomial(formula)" "The factors of a polynomial over the fractions, as [factor, power] pairs. A number comes first when it is not 1."
  '(("formula" "a polynomial with exact numbers, in one or more unknowns"))
  "unknown x; factor_polynomial(x^4 + 4)")

; factor_polynomial(2x^2 - 2) -> [[2, 1], [x - 1, 1], [x + 1, 1]]
(define math:factor_polynomial
  (function (formula)
    (define polynomial (first (read-exact-polynomials "factor_polynomial" (list formula))))
    (if (is-constant polynomial) (return (build-list (list (build-list (list formula 1))))))
    (define number (get-leading-coefficient polynomial))
    (define left (make-primitive polynomial))
    (define pairs
      (map-items
        (function (factor)
          (set factor (choose-tidy-sign factor))
          (define power 0)
          (define quotient (divide-exactly left factor))
          (while (not (= quotient nothing))
            (set left quotient)
            (set power (+ power 1))
            (set number (/ number (get-leading-coefficient factor)))
            (set quotient (if (is-constant left) nothing (divide-exactly left factor))))
          (list factor power))
        (factor-square-free-polynomial (keep-distinct-factors left))))
    (define shown
      (map-items (function (pair) (build-list (list (convert-polynomial-to-formula (first pair)) (get-second pair))))
        (sort-items (function (a b) (is-polynomial-before (first a) (first b))) pairs)))
    (build-list (if (= number 1) shown (prepend (build-list (list number 1)) shown)))))

; x^2*(x - 1)^3 -> x*(x - 1)
(define keep-distinct-factors
  (function (polynomial)
    (define axes (list-axes (list polynomial)))
    (if (> (count-items axes) 1) (return (drop-repeated-factors polynomial)))
    (define dense (convert-sparse-to-dense polynomial axes))
    (convert-dense-to-sparse
      (make-dense-primitive
        (first (divide-dense-exactly dense (find-dense-gcd dense (derive-dense-polynomial dense)))))
      axes)))

(define is-power-of-one-name
  (function (key)
    (= (count-items (keep-items (function (entry) (> (get-exponent key (get-second entry)) 0)) polynomial-names)) 1)))

; With one unknown, the highest power gets a positive number. With several, most powers of one name
; do, then most terms, then the first one shown: x - y, and x^2 - x*y + y^2.
(define choose-tidy-sign
  (function (polynomial)
    (if (= (count-items (list-axes (list polynomial))) 1)
        (return (if (< (get-leading-coefficient polynomial) 0) (scale-sparse-polynomial -1 polynomial) polynomial)))
    (define balance
      (fold-items (function (total term) (+ total (* (if (< (get-second term) 0) -1 1) (if (is-power-of-one-name (first term)) 1000 1)))) 0 (rest polynomial)))
    (if (= balance 0)
        (set balance (get-second (split-term (first (list-terms (convert-polynomial-to-formula polynomial)))))))
    (if (< balance 0) (scale-sparse-polynomial -1 polynomial) polynomial)))

; Low degrees come first, then short polynomials, then small coefficients: x, x - 1, x + 1, x^2 + 1.
(define is-polynomial-before
  (function (left right)
    (define left-size (+ (* polynomial-base (measure-degree left)) (count-items left)))
    (define right-size (+ (* polynomial-base (measure-degree right)) (count-items right)))
    (if (not (= left-size right-size)) (return (< left-size right-size)))
    (define a (rest left))
    (define b (rest right))
    (while (not (is-empty a))
      (define left-term (first a))
      (define right-term (first b))
      (if (not (= (first left-term) (first right-term))) (return (< (first left-term) (first right-term))))
      (if (not (= (get-second left-term) (get-second right-term)))
          (return (< (get-second left-term) (get-second right-term))))
      (set a (rest a))
      (set b (rest b)))
    false))

; ---- Common factors and division ----

(document 'polynomial_gcd "Polynomials" "polynomial_gcd(a, b)" "The greatest common divisor of two polynomials, with whole coefficients that share no factor."
  '(("a" "a polynomial with exact numbers, in one or more unknowns")
    ("b" "another polynomial"))
  "unknown x; polynomial_gcd(x^2 - 1, x^2 - 3x + 2)")

(define math:polynomial_gcd
  (function (a b)
    (define polynomials (read-exact-polynomials "polynomial_gcd" (list a b)))
    (define left (first polynomials))
    (define right (get-second polynomials))
    (define axes (list-axes polynomials))
    (define shared
      (if (or (is-zero-polynomial left) (is-zero-polynomial right) (not (= (count-items axes) 1)))
          (find-common-polynomial left right)
          (convert-dense-to-sparse
            (find-dense-gcd (convert-sparse-to-dense left axes) (convert-sparse-to-dense right axes)) axes)))
    (if (is-zero-polynomial shared) 0 (convert-polynomial-to-formula (choose-tidy-sign shared)))))

(document 'polynomial_divide "Polynomials" "polynomial_divide(a, b)" "Long division of polynomials in one unknown: [quotient, remainder], with a = quotient*b + remainder."
  '(("a" "a polynomial of one unknown")
    ("b" "the divisor, not 0"))
  "unknown x; polynomial_divide(x^3 - 1, x - 2)")

(define math:polynomial_divide
  (function (a b)
    (define polynomials (read-exact-polynomials "polynomial_divide" (list a b)))
    (if (is-zero-polynomial (get-second polynomials)) (fail "polynomial_divide cannot divide by 0"))
    (define axes (list-axes polynomials))
    (if (> (count-items axes) 1)
        (fail "polynomial_divide needs polynomials of one unknown, got" (format-math a) "and" (format-math b)))
    (define result
      (divide-dense-exactly
        (convert-sparse-to-dense (first polynomials) axes)
        (convert-sparse-to-dense (get-second polynomials) axes)))
    (build-list
      (map-items
        (function (dense) (convert-polynomial-to-formula (convert-dense-to-sparse dense axes)))
        result))))

; (quotient remainder) over the fractions.
(define divide-dense-exactly
  (function (dividend divisor)
    (define steps (- (count-items dividend) (count-items divisor)))
    (define quotient '())
    (while (>= steps 0)
      (define factor (/ (first dividend) (first divisor)))
      (set quotient (prepend factor quotient))
      (define padded (join-lists (rest divisor) (map-items (function (index) 0) (count-to steps))))
      (set dividend
        (combine-items (function (a b) (- a (* factor b))) (rest dividend) padded))
      (set steps (- steps 1)))
    (list (reverse-items quotient) (drop-zero-numbers dividend))))

(document 'discriminant "Polynomials" "discriminant(p, x)" "The discriminant of p as a polynomial of x. It is 0 when p has a double root."
  '(("p" "a polynomial of x. Other unknowns can appear")
    ("x" "the unknown of the polynomial"))
  "unknown a, b, c, x; discriminant(a*x^2 + b*x + c, x)")

; The resultant of p and its derivative, divided by the first coefficient, with a sign.
(define math:discriminant
  (function (p x)
    (if (not (is-unknown x)) (fail "discriminant needs an unknown, like discriminant(x^2 - 1, x), got" (format-math x)))
    (define polynomial (first (read-exact-polynomials "discriminant" (list p))))
    (define weight (get-name-weight x))
    (define degree (measure-name-degree polynomial weight))
    (if (= degree 0) (fail "discriminant needs a polynomial that contains" (format-math x)))
    (if (= degree 1) (return 1))
    (define result
      (divide-exactly (compute-resultant polynomial (derive-polynomial polynomial weight) weight)
                      (first (list-name-coefficients polynomial weight))))
    (define turns (/ (* degree (- degree 1)) 2))
    (convert-polynomial-to-formula
      (if (is-integer (/ turns 2)) result (scale-sparse-polynomial -1 result)))))
