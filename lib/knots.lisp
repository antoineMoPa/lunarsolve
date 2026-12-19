; Knots and their polynomials.
;
; A knot is a closed braid: the number 1 crosses strands 1 and 2, 2 crosses strands 2 and 3, and
; -1 is the opposite crossing of 1. [1, 1, 1] is the trefoil.

(load "matrices.lisp")
(load "graphs.lisp")
(load "point_sets.lisp")

(define named-braids
  '(("unknot" ()) ("trefoil" (1 1 1)) ("figure eight" (1 -2 1 -2)) ("cinquefoil" (1 1 1 1 1))
    ("three twist" (1 1 1 2 -1 2)) ("stevedore" (1 1 2 -1 -3 2 -3))))

(define maximum-crossings 40)
(define maximum-strand 12)

(define read-braid
  (function (name value)
    (define found (keep-items (function (entry) (= (first entry) value)) named-braids))
    (if (not (is-empty found)) (return (get-second (first found))))
    (if (not (is-math-list value))
        (fail name "knows" (join-texts (join-with ", " (map-items first named-braids)) ",")
              "or a braid like [1, 1, 1], got" (format-math value)))
    (define crossings (rest value))
    (if (has-item (function (item) (or (not (is-integer item)) (= item 0))) crossings)
        (fail name "needs a braid of whole numbers that are not 0, like [1, -2, 1, -2], got" (format-math value)))
    (if (> (count-items crossings) maximum-crossings)
        (fail name "takes up to" maximum-crossings "crossings"))
    (if (has-item (function (item) (or (> item maximum-strand) (< item (- maximum-strand)))) crossings)
        (fail name "takes crossings from" (- maximum-strand) "to" maximum-strand))
    crossings))

; ---- The Burau matrix ----

; Crossing i multiplies the matrix by the identity with a change in row i: 1 at column i - 1
; times t, -t at column i, and 1 at column i + 1. Only three columns of the product change.
; The opposite crossing has the inverse: 1, -1/t and 1/t.
(define apply-crossing
  (function (row crossing t)
    (define at (- (if (< crossing 0) (- crossing) crossing) 1))
    (define pivot (get-item-at row at))
    (define before (if (> crossing 0) t 1))
    (define middle (if (> crossing 0) (- t) (/ -1 t)))
    (define after (if (> crossing 0) 1 (/ 1 t)))
    (define index -1)
    (map-items
      (function (item)
        (set index (+ index 1))
        (if (= index at) (* middle pivot)
        (if (= index (- at 1)) (+ item (* before pivot))
        (if (= index (+ at 1)) (+ item (* after pivot)) item))))
      row)))

; det(I - Burau) / (1 + t + ... + t^(strands - 1)), at a number t above 0.
(define compute-alexander-value
  (function (crossings size t)
    (define rows
      (map-items
        (function (row)
          (fold-items (function (row crossing) (apply-crossing row crossing t)) row crossings))
        (make-identity-rows size)))
    (define difference
      (combine-items (function (left right) (combine-items - left right))
                     (make-identity-rows size) rows))
    (define total 1)
    (map-items (function (index) (set total (+ 1 (* t total)))) (count-to size))
    (/ (compute-numeric-determinant difference) total)))

; ---- From values to a polynomial ----

; Newton's divided differences at 2, 3, 4... Returns coefficients from the constant up.
(define interpolate-values
  (function (values)
    (define column values)
    (define gap 1)
    (define slopes '())
    (while (not (is-empty column))
      (set slopes (prepend (first column) slopes))
      (define step gap)
      (set column
        (if (is-empty (rest column)) '()
            (map-items (function (number) (/ number step))
              (combine-items (function (next number) (- next number)) (rest column) column))))
      (set gap (+ gap 1)))
    (define place (+ (count-items slopes) 1))
    (fold-items
      (function (coefficients slope)
        (define shift place)
        (set place (- place 1))
        (add-coefficients (list slope) (add-coefficients (prepend 0 coefficients) coefficients (- shift)) 1))
      '() slopes)))

(define drop-zeros-at-start
  (function (coefficients)
    (while (if (is-empty coefficients) false (= (first coefficients) 0))
      (set coefficients (rest coefficients)))
    coefficients))

; The coefficients, from the constant up. The last one is above 0, and so the first is not 0.
(define compute-alexander-coefficients
  (function (crossings)
    (define size
      (fold-items (function (best item) (find-largest-number (list best item (- item)))) 0 crossings))
    (define opposite (count-items (keep-items (function (item) (< item 0)) crossings)))
    (define values
      (map-items
        (function (index)
          (define t (+ index 2))
          (* (raise t opposite) (compute-alexander-value crossings size t)))
        (count-to (+ (count-items crossings) 1))))
    (define coefficients (drop-zeros-at-start (interpolate-values values)))
    (define downward (drop-zeros-at-start (reverse-items coefficients)))
    (define sign (if (is-empty downward) 1 (if (< (first downward) 0) -1 1)))
    (reverse-items (map-items (function (number) (* sign number)) downward))))

(document 'alexander "Knots" "alexander(knot, t)" "The Alexander polynomial of a knot. Two knots with different polynomials are different. It starts at a constant, and its highest coefficient is positive."
  '(("knot" "\"unknot\", \"trefoil\", \"figure eight\", \"cinquefoil\", \"three twist\", \"stevedore\", or a braid: 1 crosses strands 1 and 2, 2 crosses strands 2 and 3, and -1 crosses the other way")
    ("t" "an unknown, or a number"))
  "unknown t; alexander(\"figure eight\", t)")

(define math:alexander
  (function (knot t)
    (expect-formula t)
    (build-polynomial-value (compute-alexander-coefficients (read-braid "alexander" knot)) t)))
