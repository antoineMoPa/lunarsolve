; resultant, eliminate and locus: equations without one of their unknowns.
;
; Formulas first become polynomials in several unknowns, in a form that multiplies and divides
; fast: (degree (key coefficient) ...), with the highest key first. degree is at least the
; total degree of every term. A key packs the exponents of one term, polynomial-base^k times
; the exponent of name k, so that adding two keys multiplies two terms.
; geometry_proofs.lisp turns formulas into such polynomials, and back.

(load "shapes.lisp")
(load "solve.lisp")
(load "numeric.lisp")

; ---- Names and limits ----

(define polynomial-base 1024)
; Newest first: (name weight). weight is polynomial-base^k.
(define polynomial-names '())
; Newest first: (name power fraction), for name^power = fraction.
(define name-relations '())
; Newest first: (monomial divisor). sin, cos and exp of this monomial use the angle monomial/divisor.
(define angle-divisors '())
; The unknown that locus removes, when it only appears in sines and cosines. Else nothing.
(define half-angle-unknown nothing)

; How many products of two terms one call can make, so that the notebook never hangs.
(define maximum-polynomial-work 1000000)
(define polynomial-work 0)
; prove sets stops-when-too-large to false. is-too-large then becomes true instead, and every
; product and quotient becomes 1, so that the calculation ends soon. Its result means nothing.
(define stops-when-too-large true)
(define is-too-large false)

(define start-polynomials
  (function (formulas)
    (set polynomial-names '())
    (set name-relations '())
    (set polynomial-work 0)
    (set is-too-large false)
    (set stops-when-too-large true)
    (set half-angle-unknown nothing)
    (set angle-divisors (fold-items collect-angle-divisors '() formulas))))

(define report-too-large
  (function ()
    (set is-too-large true)
    (if stops-when-too-large
        (fail "this elimination is too large. Replace some unknowns by numbers, or use simpler equations"))))

(define count-work
  (function (amount)
    (set polynomial-work (+ polynomial-work amount))
    (if (> polynomial-work maximum-polynomial-work) (report-too-large))))

(define get-name-weight
  (function (name)
    (define found (keep-items (function (entry) (= (first entry) name)) polynomial-names))
    (if (not (is-empty found)) (get-second (first found))
        (do
          (define weight
            (if (is-empty polynomial-names) 1
                (* polynomial-base (get-second (first polynomial-names)))))
          (set polynomial-names (prepend (list name weight) polynomial-names))
          weight))))

(define get-exponent
  (function (key weight)
    (define shifted (floor (/ key weight)))
    (- shifted (* polynomial-base (floor (/ shifted polynomial-base))))))

; ---- Arithmetic of polynomials ----

(define zero-polynomial '(0))
(define build-constant (function (number) (if (= number 0) zero-polynomial (list 0 (list 0 number)))))
(define one-polynomial (build-constant 1))
(define build-name (function (name) (list 1 (list (get-name-weight name) 1))))
(define is-zero-polynomial (function (polynomial) (= (count-items polynomial) 1)))
(define get-leading-coefficient (function (polynomial) (get-second (get-second polynomial))))

; Its highest key is 0 when a polynomial is a number.
(define is-constant
  (function (polynomial)
    (if (= (count-items polynomial) 1) true (= (first (get-second polynomial)) 0))))

(define add-terms
  (function (left right)
    (define merged '())
    (while (and (> (count-items left) 0) (> (count-items right) 0))
      (define a (first left))
      (define b (first right))
      (define a-key (first a))
      (define b-key (first b))
      (if (> a-key b-key)
          (do (set merged (prepend a merged)) (set left (rest left)))
      (if (> b-key a-key)
          (do (set merged (prepend b merged)) (set right (rest right)))
          (do
            (define total (+ (first (rest a)) (first (rest b))))
            (if (not (= total 0)) (set merged (prepend (list a-key total) merged)))
            (set left (rest left))
            (set right (rest right))))))
    (define joined (if (> (count-items left) 0) left right))
    (while (> (count-items merged) 0)
      (set joined (prepend (first merged) joined))
      (set merged (rest merged)))
    joined))

(define add-sparse-polynomials
  (function (left right)
    (prepend (pick-larger-number (first left) (first right)) (add-terms (rest left) (rest right)))))

; terms * coefficient * the term of key
(define shift-terms
  (function (terms key coefficient)
    (define shifted '())
    (while (> (count-items terms) 0)
      (define term (first terms))
      (set shifted (prepend (list (+ (first term) key) (* (first (rest term)) coefficient)) shifted))
      (set terms (rest terms)))
    (reverse-items shifted)))

(define scale-sparse-polynomial
  (function (number polynomial)
    (if (= number 0) zero-polynomial
    (if (= number 1) polynomial
        (prepend (first polynomial) (shift-terms (rest polynomial) 0 number))))))

(define subtract-polynomials
  (function (left right) (add-sparse-polynomials left (scale-sparse-polynomial -1 right))))

; Adds sorted lists of terms two by two, so that long lists merge few times.
(define add-all-terms
  (function (lists)
    (while (> (count-items lists) 1)
      (define halved '())
      (while (> (count-items lists) 1)
        (set halved (prepend (add-terms (first lists) (get-second lists)) halved))
        (set lists (rest (rest lists))))
      (set lists (join-lists lists halved)))
    (if (is-empty lists) '() (first lists))))

(define multiply-sparse-polynomials
  (function (left right)
    (if (> (count-items left) (count-items right))
        (do (define longer left) (set left right) (set right longer)))
    (if (is-zero-polynomial left) (return zero-polynomial))
    (count-work (* (count-items left) (count-items right)))
    (if is-too-large (return one-polynomial))
    (define degree (+ (first left) (first right)))
    (if (>= degree polynomial-base)
        (do
          (set degree (+ (measure-degree left) (measure-degree right)))
          (if (>= degree polynomial-base) (do (report-too-large) (return one-polynomial)))))
    (define products '())
    (define terms (rest left))
    (while (> (count-items terms) 0)
      (define term (first terms))
      (set products (prepend (shift-terms (rest right) (first term) (first (rest term))) products))
      (set terms (rest terms)))
    (prepend degree (add-all-terms products))))

(define raise-polynomial
  (function (base exponent)
    (if (= exponent 0) one-polynomial
    (if (= exponent 1) base
        (do
          (define half (floor (/ exponent 2)))
          (define squared (raise-polynomial (multiply-sparse-polynomials base base) half))
          (if (= exponent (* 2 half)) squared (multiply-sparse-polynomials squared base)))))))

; The exact total degree.
(define measure-degree
  (function (polynomial)
    (fold-items
      (function (largest term)
        (pick-larger-number largest
          (fold-items (function (total entry) (+ total (get-exponent (first term) (get-second entry))))
                      0 polynomial-names)))
      0
      (rest polynomial))))

; True when every exponent of key is at least the one of divisor.
(define is-key-divisible
  (function (key divisor)
    (if (< key divisor) false
        (do
          (define names polynomial-names)
          (while (> (count-items names) 0)
            (define weight (get-second (first names)))
            (if (< (get-exponent key weight) (get-exponent divisor weight)) (return false))
            (set names (rest names)))
          true))))

; left/right, or nothing when the division leaves a remainder.
(define divide-exactly
  (function (left right)
    (if is-too-large (return one-polynomial))
    (if (is-constant right) (return (scale-sparse-polynomial (/ 1 (get-leading-coefficient right)) left)))
    (define divisor-key (first (get-second right)))
    (define divisor-number (get-leading-coefficient right))
    (define divisor-rest (rest (rest right)))
    (define remainder (rest left))
    (define quotient '())
    (while (> (count-items remainder) 0)
      (define term (first remainder))
      (if (not (is-key-divisible (first term) divisor-key)) (return nothing))
      (count-work (count-items right))
      (if is-too-large (return one-polynomial))
      (define key (- (first term) divisor-key))
      (define number (/ (first (rest term)) divisor-number))
      (set quotient (prepend (list key number) quotient))
      (set remainder (add-terms (rest remainder) (shift-terms divisor-rest key (- number)))))
    (define result (prepend 0 (reverse-items quotient)))
    (prepend (measure-degree result) (rest result))))

; Divides by the number that all coefficients share. The first coefficient becomes positive.
(define measure-content
  (function (polynomial)
    (define top 0)
    (define bottom 1)
    (define terms (rest polynomial))
    (while (> (count-items terms) 0)
      (define number (get-second (first terms)))
      (set top (discrete-math 'gcd top (get-numerator number)))
      (set bottom (discrete-math 'lcm bottom (get-denominator number)))
      (set terms (rest terms)))
    (/ top bottom)))

(define make-primitive
  (function (polynomial)
    (if (is-zero-polynomial polynomial) polynomial
        (do
          (define content (measure-content polynomial))
          (scale-sparse-polynomial
            (/ (if (< (get-leading-coefficient polynomial) 0) -1 1) content)
            polynomial)))))

; ---- One name at a time ----

(define measure-name-degree
  (function (polynomial weight)
    (define largest 0)
    (define terms (rest polynomial))
    (while (> (count-items terms) 0)
      (set largest (pick-larger-number largest (get-exponent (first (first terms)) weight)))
      (set terms (rest terms)))
    largest))

; The coefficients of a polynomial of one name, highest power first. Each is a polynomial.
(define list-name-coefficients
  (function (polynomial weight)
    (define pairs
      (map-items
        (function (term)
          (define exponent (get-exponent (first term) weight))
          (list exponent (list (- (first term) (* exponent weight)) (get-second term))))
        (rest polynomial)))
    (define power 0)
    (define coefficients '())
    (define top (measure-name-degree polynomial weight))
    (while (<= power top)
      (define terms (map-items get-second (keep-items (function (pair) (= (first pair) power)) pairs)))
      (set coefficients (prepend (prepend (first polynomial) terms) coefficients))
      (set power (+ power 1)))
    coefficients))

(define join-name-coefficients
  (function (coefficients weight)
    (define power 0)
    (define degree 0)
    (define lists '())
    (define left (reverse-items coefficients))
    (while (not (is-empty left))
      (set degree (pick-larger-number degree (+ power (first (first left)))))
      (set lists (prepend (shift-terms (rest (first left)) (* power weight) 1) lists))
      (set power (+ power 1))
      (set left (rest left)))
    (prepend degree (add-all-terms lists))))

(define drop-leading-zeros
  (function (coefficients)
    (while (and (> (count-items coefficients) 0) (is-zero-polynomial (first coefficients)))
      (set coefficients (rest coefficients)))
    coefficients))

(define list-polynomial-names
  (function (polynomial)
    (keep-items (function (entry) (> (measure-name-degree polynomial (get-second entry)) 0))
                polynomial-names)))

(define derive-polynomial
  (function (polynomial weight)
    (define terms
      (keep-items (function (term) (not (= (get-second term) 0)))
        (map-items
          (function (term)
            (list (- (first term) weight) (* (get-second term) (get-exponent (first term) weight))))
          (rest polynomial))))
    (prepend (first polynomial) terms)))

; ---- Resultants ----

; left times a power of the first coefficient of right, modulo right. Both are lists of coefficients.
(define find-pseudo-remainder
  (function (left right)
    (define lead (first right))
    (define missing (+ 1 (- (count-items left) (count-items right))))
    (while (and (>= (count-items left) (count-items right)) (> (count-items left) 0))
      (define factor (scale-sparse-polynomial -1 (first left)))
      (define others (rest left))
      (define subtracted (rest right))
      (define next '())
      (while (> (count-items others) 0)
        (define scaled (multiply-sparse-polynomials lead (first others)))
        (if (> (count-items subtracted) 0)
            (do
              (set scaled (add-sparse-polynomials scaled (multiply-sparse-polynomials factor (first subtracted))))
              (set subtracted (rest subtracted))))
        (set next (prepend scaled next))
        (set others (rest others)))
      (set left (drop-leading-zeros (reverse-items next)))
      (set missing (- missing 1)))
    ; A coefficient that became 0 skipped a step: its power of lead is still missing.
    (if (or (is-empty left) (= missing 0)) left
        (do
          (define multiplier (raise-polynomial lead missing))
          (map-items (function (item) (multiply-sparse-polynomials item multiplier)) left)))))

; The subresultant algorithm: Euclid's, where each step divides by what it is known to contain.
; Returns (resultant last-remainder). The last remainder is a multiple of the common factor.
(define run-subresultants
  (function (left right)
    (define sign 1)
    (define is-odd (function (number) (not (is-integer (/ number 2)))))
    (if (< (count-items left) (count-items right))
        (do
          (define longer right)
          (set right left)
          (set left longer)
          (if (and (is-odd (- (count-items left) 1)) (is-odd (- (count-items right) 1))) (set sign -1))))
    (if (is-empty right) (return (list zero-polynomial left)))
    (define g one-polynomial)
    (define h one-polynomial)
    (while (> (count-items right) 1)
      (define gap (- (count-items left) (count-items right)))
      (if (and (is-odd (- (count-items left) 1)) (is-odd (- (count-items right) 1))) (set sign (- sign)))
      (define remainder (find-pseudo-remainder left right))
      (define divisor (multiply-sparse-polynomials g (raise-polynomial h gap)))
      (set left right)
      (if (is-empty remainder) (return (list zero-polynomial left)))
      (set right (map-items (function (item) (divide-exactly item divisor)) remainder))
      (set g (first left))
      (if (= gap 1) (set h g))
      (if (> gap 1) (set h (divide-exactly (raise-polynomial g gap) (raise-polynomial h (- gap 1))))))
    (define degree (- (count-items left) 1))
    (define last
      (if (= degree 0) one-polynomial
          (divide-exactly (raise-polynomial (first right) degree) (raise-polynomial h (- degree 1)))))
    (list (scale-sparse-polynomial sign last) right)))

(define compute-resultant
  (function (left right weight)
    (if (or (is-zero-polynomial left) (is-zero-polynomial right)) zero-polynomial
        (first (run-subresultants (list-name-coefficients left weight)
                                  (list-name-coefficients right weight))))))

; ---- Common factors ----

; The value of each name at a fixed point, far from special places.
(define test-values '(37 -53 71 89 -101 113 -131 149 163 -179 191 -199))

; The coefficients of one name, as numbers, once the other names have their test values.
(define list-tested-coefficients
  (function (polynomial weight)
    (define value-pairs '())
    (define names polynomial-names)
    (define values '())
    (while (not (is-empty names))
      (if (is-empty values) (set values test-values))
      (if (not (= (get-second (first names)) weight))
          (set value-pairs (prepend (list (get-second (first names)) (first values)) value-pairs)))
      (set values (rest values))
      (set names (rest names)))
    (map-items
      (function (coefficient)
        (fold-items
          (function (total term)
            (+ total
               (fold-items
                 (function (product pair)
                   (* product (raise-number (get-second pair) (get-exponent (first term) (first pair)))))
                 (get-second term)
                 value-pairs)))
          0
          (rest coefficient)))
      (list-name-coefficients polynomial weight))))

; At most this degree of weight is left in the common factor of left and right.
(define bound-common-degree
  (function (left right weight)
    (define a (list-tested-coefficients left weight))
    (define b (list-tested-coefficients right weight))
    (define smaller (- (if (< (count-items a) (count-items b)) (count-items a) (count-items b)) 1))
    (if (or (= (first a) 0) (= (first b) 0)) (return smaller))
    (while (not (is-empty b))
      (define divisor b)
      (while (>= (count-items a) (count-items divisor))
        (define ratio (/ (first a) (first divisor)))
        (define padded divisor)
        (set a
          (reverse-items
            (fold-items
              (function (next item)
                (define value (if (is-empty padded) item (- item (* ratio (first padded)))))
                (if (not (is-empty padded)) (set padded (rest padded)))
                (prepend value next))
              '()
              a)))
        (set a (rest a))
        (while (and (not (is-empty a)) (= (first a) 0)) (set a (rest a))))
      (define shorter a)
      (set a divisor)
      ; Dividing by the first coefficient keeps the numbers short.
      (set b (if (is-empty shorter) '()
                 (map-items (function (item) (/ item (first shorter))) shorter))))
    (- (count-items a) 1)))

(define find-common-factor-of-all
  (function (polynomials)
    (define factor zero-polynomial)
    (while (and (not (is-empty polynomials))
                (or (is-zero-polynomial factor) (not (is-constant factor))))
      (set factor (find-common-polynomial factor (first polynomials)))
      (set polynomials (rest polynomials)))
    factor))

(define find-common-polynomial
  (function (left right)
    (if (is-zero-polynomial left) (return (make-primitive right)))
    (if (is-zero-polynomial right) (return (make-primitive left)))
    (if (or (is-constant left) (is-constant right)) (return one-polynomial))
    (define best nothing)
    (define best-bound 0)
    (define names polynomial-names)
    (while (not (is-empty names))
      (define weight (get-second (first names)))
      (define left-degree (measure-name-degree left weight))
      (define right-degree (measure-name-degree right weight))
      (if (> (+ left-degree right-degree) 0)
          (do
            (define bound
              (if (or (= left-degree 0) (= right-degree 0)) 0 (bound-common-degree left right weight)))
            ; The common factor does not contain this name: it divides every coefficient.
            (if (= bound 0)
                (return (find-common-factor-of-all
                  (sort-items (function (a b) (< (count-items a) (count-items b)))
                    (join-lists (list-name-coefficients left weight)
                                (list-name-coefficients right weight))))))
            (if (or (= best nothing) (< bound best-bound))
                (do (set best weight) (set best-bound bound)))))
      (set names (rest names)))
    (define shorter (if (< (count-items left) (count-items right)) left right))
    (if (not (= (divide-exactly (if (= shorter left) right left) shorter) nothing))
        (return (make-primitive shorter)))
    (define left-content (find-name-content left best))
    (define right-content (find-name-content right best))
    (define last
      (get-second
        (run-subresultants
          (list-name-coefficients (divide-exactly left left-content) best)
          (list-name-coefficients (divide-exactly right right-content) best))))
    (define shared (find-common-polynomial left-content right-content))
    (if (= (count-items last) 1) shared
        (do
          (define joined (make-primitive (join-name-coefficients last best)))
          (make-primitive
            (multiply-sparse-polynomials shared (divide-exactly joined (find-name-content joined best))))))))

; The common factor of the coefficients of one name.
(define find-name-content
  (function (polynomial weight)
    (find-common-factor-of-all
      (sort-items (function (a b) (< (count-items a) (count-items b)))
        (keep-items (function (item) (not (is-zero-polynomial item)))
          (list-name-coefficients polynomial weight))))))

; x^2*(y - 1)^3 -> x*(y - 1)
(define drop-repeated-factors
  (function (polynomial)
    (if (is-constant polynomial) (return (make-primitive polynomial)))
    (define weight (get-second (first (list-polynomial-names polynomial))))
    (define content (find-name-content polynomial weight))
    (define main (make-primitive (divide-exactly polynomial content)))
    (define repeated (find-common-polynomial main (derive-polynomial main weight)))
    (make-primitive
      (multiply-sparse-polynomials (drop-repeated-factors content) (divide-exactly main repeated)))))

; ---- Eliminating ----

; The weights of the names that contain x, like sqrt(x + 1), apart from x itself.
(define list-names-with
  (function (x)
    (map-items get-second
      (keep-items
        (function (entry) (and (not (= (first entry) x)) (contains-variable (first entry) x)))
        polynomial-names))))

(define has-relation
  (function (name) (has-item (function (relation) (= (first relation) name)) name-relations)))

; A root, a sine or a cosine can be removed with its unknown. Another function cannot.
(define check-removable-names
  (function (name unknowns)
    (map-items
      (function (entry)
        (define inner (first entry))
        (if (and (is-list inner) (not (has-relation inner)) (not (is-call-to 'sin inner))
                 (has-item (function (x) (contains-variable inner x)) unknowns))
            (fail name "needs polynomials, fractions and roots of the unknown, got" (format-math inner))))
      polynomial-names)))

; The relations of these names as polynomials: r^2 = a/b becomes b*r^2 - a.
(define list-relation-polynomials
  (function (weights)
    (map-items
      (function (relation)
        (define fraction (get-third relation))
        (subtract-polynomials
          (multiply-sparse-polynomials
            (raise-polynomial (build-name (first relation)) (get-second relation))
            (multiply-factors (get-second fraction)))
          (first fraction)))
      (keep-items
        (function (relation) (contains-item weights (get-name-weight (first relation))))
        name-relations))))

; Without zeros and repeated polynomials.
(define merge-polynomials
  (function (polynomials)
    (fold-items
      (function (kept polynomial)
        (if (or (is-zero-polynomial polynomial)
                (has-item (function (other) (= (rest other) (rest polynomial))) kept))
            kept
            (join-lists kept (list polynomial))))
      '()
      polynomials)))

; The (weight polynomial) of lowest degree in its name, then with the fewest terms. nothing when
; no polynomial contains these names.
(define choose-pivot
  (function (polynomials weights)
    (define best nothing)
    (define best-cost 0)
    (map-items
      (function (weight)
        (map-items
          (function (polynomial)
            (define degree (measure-name-degree polynomial weight))
            (define cost (+ (* degree 10000) (count-items polynomial)))
            (if (and (> degree 0) (or (= best nothing) (< cost best-cost)))
                (do (set best (list weight polynomial)) (set best-cost cost))))
          polynomials))
      weights)
    best))

; Polynomials without the names of weights. Each step removes one name, with the resultants of
; its simplest polynomial and each other one.
(define eliminate-names
  (function (polynomials weights)
    (set polynomials (merge-polynomials (map-items drop-repeated-factors polynomials)))
    (define pivot (choose-pivot polynomials weights))
    (if (= pivot nothing) (return polynomials))
    (define weight (first pivot))
    (define chosen (get-second pivot))
    (eliminate-names
      (map-items
        (function (polynomial)
          (if (= (measure-name-degree polynomial weight) 0) polynomial
              (compute-resultant chosen polynomial weight)))
        (keep-items (function (polynomial) (not (= polynomial chosen))) polynomials))
      (keep-items (function (other) (not (= other weight))) weights))))

(define build-equation
  (function (polynomial)
    (define formula (build-tidy-formula (first (reduce-fraction (build-whole-fraction polynomial)))))
    (if (= formula 0) true
    (if (is-number formula) false
        (list '== formula 0)))))

(document 'resultant "Geometry" "resultant(p, q, unknown)" "A formula without unknown, which is 0 where p and q share a root. Fractions are multiplied out first."
  '(("p, q" "polynomials of unknown, or equations written with ==. Other unknowns can appear")
    ("unknown" "the unknown to remove"))
  "unknown x, a; resultant(x^2 - a, x^2 - 3x + 2, x)")

(define math:resultant
  (function (p q x)
    (expect-unknown x)
    (define formulas (map-items convert-equation-to-formula (list p q)))
    (start-polynomials formulas)
    (define weight (get-name-weight x))
    (define polynomials (map-items convert-equation-to-polynomial formulas))
    (if (not (is-empty (list-names-with x)))
        (fail "resultant needs two polynomials of" (format-math x)))
    (convert-polynomial-to-formula
      (first (reduce-fraction (build-whole-fraction
        (compute-resultant (first polynomials) (get-second polynomials) weight)))))))

(document 'eliminate "Geometry" "eliminate(equations, unknowns)" "Equations without unknowns, true for every solution of the first ones. They can have more solutions."
  '(("equations" "a list of equations. A formula alone means formula == 0")
    ("unknowns" "the unknowns to remove, as a list"))
  "unknown x, y, t; eliminate([x == t^2, y == t^3], [t])")

(define math:eliminate
  (function (equations unknowns)
    (set unknowns
      (map-items expect-unknown (if (is-math-list unknowns) (rest unknowns) (list unknowns))))
    (define formulas
      (map-items convert-equation-to-formula
        (if (is-math-list equations) (rest equations) (list equations))))
    (start-polynomials formulas)
    (define weights (map-items get-name-weight unknowns))
    (define polynomials (map-items convert-equation-to-polynomial formulas))
    (check-removable-names "eliminate" unknowns)
    (map-items
      (function (x) (set weights (merge-roots weights (list-names-with x))))
      unknowns)
    (build-list
      (keep-items (function (equation) (not (= equation true)))
        (map-items build-equation
          (eliminate-names (join-lists polynomials (list-relation-polynomials weights)) weights))))))

; ---- Locus ----

; The weights to remove: u itself, or the half angle when u only appears inside sines and
; cosines, then the roots that contain it.
(define choose-moving-weights
  (function (u)
    (define moving
      (keep-items (function (name) (contains-variable name u)) (map-items first polynomial-names)))
    (define movers (keep-items (function (name) (not (has-relation name))) moving))
    (if (not (= (count-items movers) 1))
        (fail "locus needs" (format-math u) "in polynomials, fractions and roots, or only inside sin and cos of one angle"))
    (define mover (first movers))
    (if (and (is-list mover) (not (contains-item '(half-angle exp) (first mover))))
        (fail "locus cannot remove" (format-math u) "from" (format-math mover)))
    (map-items get-name-weight
      (prepend mover (keep-items (function (name) (not (= name mover))) moving)))))

; Without the factors that contain neither x nor y.
(define drop-fixed-factors
  (function (polynomial)
    (define coefficients
      (fold-items
        (function (all item) (join-lists all (list-name-coefficients item (get-name-weight 'y))))
        '()
        (list-name-coefficients polynomial (get-name-weight 'x))))
    (divide-exactly polynomial
      (find-common-factor-of-all
        (sort-items (function (a b) (< (count-items a) (count-items b)))
          (keep-items (function (item) (not (is-zero-polynomial item))) coefficients))))))

; x*denominator - numerator, once their common factors are gone.
(define build-coordinate-polynomial
  (function (name fraction)
    (define top (first fraction))
    (define bottom (multiply-factors (get-second fraction)))
    (define shared (find-common-polynomial top bottom))
    (subtract-polynomials
      (multiply-sparse-polynomials (build-name name) (divide-exactly bottom shared))
      (divide-exactly top shared))))

(document 'locus "Geometry" "locus(point, unknown)" "The equation in x and y of the path that point traces when unknown moves. The equation can also hold at extra points, which the moving point never reaches."
  '(("point" "a point like [u, u^2], whose coordinates contain unknown: fractions, roots, or sin and cos of one angle")
    ("unknown" "the unknown that moves the point"))
  "unknown u; locus([u, u^2/4], u)")

(define math:locus
  (function (point u)
    (expect-point "locus" point)
    (expect-unknown u)
    (map-items
      (function (name)
        (if (contains-variable point name)
            (fail "locus writes its equation with x and y, so the point cannot contain" name)))
      '(x y))
    (define coordinates (map-items math:simplify (rest point)))
    (define named (combine-items list '(x y) coordinates))
    (define fixed (keep-items (function (pair) (not (contains-variable (get-second pair) u))) named))
    (if (= (count-items fixed) 2)
        (fail "this point does not move: its coordinates do not contain" (format-math u)))
    (start-polynomials coordinates)
    (set half-angle-unknown u)
    (if (not (is-empty fixed))
        (return (build-equation (convert-equation-to-polynomial
          (subtract (first (first fixed)) (get-second (first fixed)))))))
    (define polynomials
      (map-items
        (function (pair)
          (build-coordinate-polynomial (first pair)
            (reduce-fraction (convert-formula-to-fraction (get-second pair)))))
        named))
    (define weights (choose-moving-weights u))
    ; The path satisfies each polynomial that is left, so also their common factor.
    (build-equation
      (drop-fixed-factors
        (find-common-factor-of-all
          (eliminate-names (join-lists polynomials (list-relation-polynomials weights)) weights))))))
