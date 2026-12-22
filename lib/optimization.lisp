; The smallest and largest values of a formula, exactly.
;
; With one unknown, the candidates are the zeros of the derivative, the points where the formula
; breaks, like the corner of abs, and the ends of the set. Where an end is open or infinite, a
; limit tells whether the formula goes beyond every candidate.

(load "inequalities.lisp")

(define read-optimization-arguments
  (function (name arguments)
    (define size (count-items arguments))
    (define usage (join-texts "write " name "(formula), or " name "(formula, x, interval(0, 1))"))
    (if (or (< size 1) (> size 3)) (fail usage))
    (define formula (math:simplify (expect-formula (first arguments))))
    (define unknowns (list-variables formula))
    (define x (if (> size 1) (get-second arguments) (if (is-empty unknowns) nothing (first unknowns))))
    (if (not (is-unknown x)) (fail usage))
    (if (has-item (function (unknown) (not (= unknown x))) unknowns)
        (fail name "works with one unknown. With several, use critical_points(formula, [x, y])"))
    (define domain (if (= size 3) (expect-set name (get-third arguments)) (build-all-reals)))
    (if (= domain empty-set) (fail name "needs a set that is not empty"))
    (set domain (keep-real-values formula x domain))
    (if (= domain empty-set) (fail name "found no real value of" (format-math formula)))
    (if (or (contains-call-to 'sin formula x) (contains-call-to 'cos formula x))
        (check-bounded-domain name domain))
    (list formula x domain)))

; ln(u) is real only for u > 0, and a root like sqrt(u) only for u >= 0. This handles each u that is
; a polynomial.
(define keep-real-values
  (function (formula x domain)
    (if (or (not (is-list formula)) (not (contains-variable formula x))) (return domain))
    (define inside (get-second formula))
    (define name
      (if (is-call-to 'ln formula) '>
      (if (and (is-call-to '^ formula) (is-number (get-third formula)) (not (is-integer (get-third formula))))
          (if (< (get-third formula) 0) '> '>=)
          nothing)))
    (if (and (not (= name nothing)) (contains-variable inside x)
             (not (= (list-polynomial-coefficients inside x) nothing)))
        (set domain (intersect-sets domain (solve-comparison (list name inside 0) x))))
    (fold-items (function (kept part) (if (= kept empty-set) kept (keep-real-values part x kept))) domain (rest formula))))

; sin and cos repeat: without bounds, they have no end of candidates.
(define check-bounded-domain
  (function (name domain)
    (if (has-item is-infinite (list-set-bounds domain))
        (fail name "needs an interval for sin and cos, like interval(0, 2*pi)"))))

(define list-stationary-points
  (function (formula x domain)
    (define slope (divide-by-exponentials (math:simplify (math:derive formula x)) x))
    (define bounds (map-items find-real-value (list-set-bounds domain)))
    (define low (fold-items pick-lower (first bounds) bounds))
    (define high (fold-items (function (a b) (if (> a b) a b)) (first bounds) bounds))
    (define find-zeros
      (function (part)
        (if (not (contains-variable part x)) '()
        (if (or (contains-call-to 'sin part x) (contains-call-to 'cos part x))
            (list-trigonometric-zeros part x low high)
            (list-real-zeros part x)))))
    (fold-items (function (found part) (merge-roots found (find-zeros part)))
      (find-zeros slope) (list-breaking-parts formula x))))

; exp(u) is never 0: (1 - x)*exp(-x) has the zeros of 1 - x.
(define divide-by-exponentials
  (function (formula x)
    (define found
      (keep-items (function (part) (and (is-call-to 'exp part) (contains-variable part x)))
        (rest (math:list_parts formula))))
    (if (is-empty found) formula
        (do
          (define changed
            (math:simplify (math:expand (multiply formula (list 'exp (multiply -1 (get-second (first found))))))))
          (if (contains-call-to 'exp changed x) formula changed)))))

; Zeros of a product of parts, where each part is sin(u), cos(u) or has no sin and cos.
(define list-trigonometric-zeros
  (function (formula x low high)
    (define factors (keep-items (function (factor) (contains-variable factor x)) (list-term-factors formula)))
    (fold-items
      (function (found factor)
        (define base (if (is-call-to '^ factor) (get-second factor) factor))
        (if (and (not (is-call-to 'sin base)) (not (is-call-to 'cos base))
                 (or (contains-call-to 'sin base x) (contains-call-to 'cos base x)))
            (fail "cannot find where the derivative is 0 yet:" (format-math formula)))
        (merge-roots found
          (if (or (is-call-to 'sin base) (is-call-to 'cos base)) (list-zeros-between base x (- low 1) (+ high 1))
              (list-real-zeros base x))))
      '() factors)))

; direction is 1 for the smallest value and -1 for the largest. Returns [value, [points]].
(define find-best-value
  (function (name arguments direction)
    (define parts (read-optimization-arguments name arguments))
    (define formula (first parts))
    (define x (get-second parts))
    (define domain (get-third parts))
    (define singular-parts (list-singular-parts formula x))
    (define is-singular
      (function (point) (has-item (function (part) (= (math:simplify (math:replace part x point)) 0)) singular-parts)))
    (define pieces (list-pieces domain))
    (define inside
      (keep-items (function (point) (holds-number domain (find-real-value point))) (list-stationary-points formula x domain)))
    (define ends (keep-items (function (point) (= (is-member point domain) true)) (list-set-bounds domain)))
    (define points (merge-roots '() (join-lists inside ends)))
    (define best nothing)
    (define best-points '())
    (define measure (function (value) (* direction (find-real-value value))))
    (map-items
      (function (point)
        (define value (if (is-singular point) nothing (math:simplify (math:replace formula x point))))
        (if (not (= value nothing))
            (if (not (= (find-real-value value) nothing))
                (do
                  (define gap (if (= best nothing) -1 (- (measure value) (measure best))))
                  (if (< (get-size gap) 1/1000000000000) (set best-points (join-lists best-points (list point)))
                  (if (< gap 0) (do (set best value) (set best-points (list point)))))))))
      points)
    ; What the formula tends to without reaching it. The best of these limits wins.
    (define best-limit nothing)
    (define limit-point nothing)
    (define check-limit
      (function (point side)
        (define limit (find-limit formula x point side))
        (if (= limit nothing)
            (fail (join-texts name " cannot find the limit at " (format-math point) ": " (explain-limit-problem))))
        (define size (find-real-value limit))
        (if (and (not (= size nothing))
                 (or (= best nothing) (< (- (* direction size) (measure best)) -1/1000000000000))
                 (or (= best-limit nothing) (< (* direction size) (measure best-limit))))
            (do (set best-limit limit) (set limit-point point)))))
    (map-items
      (function (piece)
        (if (not (= (get-low piece) (get-high piece)))
            (do
              (if (not (has-low piece)) (check-limit (get-low piece) 1))
              (if (not (has-high piece)) (check-limit (get-high piece) -1))
              (map-items
                (function (point)
                  (define position (find-real-value point))
                  (if (and (is-singular point) (>= position (find-real-value (get-low piece)))
                           (<= position (find-real-value (get-high piece))))
                      (do
                        (if (> position (find-real-value (get-low piece))) (check-limit point -1))
                        (if (< position (find-real-value (get-high piece))) (check-limit point 1)))))
                points))))
      pieces)
    (if (not (= best-limit nothing))
        (fail (join-texts "there is no " (if (= direction 1) "smallest" "largest") " value: the formula tends to "
                          (format-math best-limit) " when " (format-math x) " tends to " (format-math limit-point))))
    (if (= best nothing) (fail name "found no real value of" (format-math formula)))
    (build-list (list best (build-list (sort-real-roots best-points))))))

(document 'minimize "Optimization" "minimize(formula, x, set)" "The smallest value of formula, and the list of x where it happens: [value, [x...]]."
  '(("formula" "a formula of one unknown")
   ("x" "the unknown. Optional")
   ("set" "where x can be, like interval(0, 1). Optional: all real numbers"))
  "unknown x; minimize(x^2 + x)")

(define math:minimize (function (arguments) (find-best-value "minimize" arguments 1)))

(document 'maximize "Optimization" "maximize(formula, x, set)" "The largest value of formula, and the list of x where it happens: [value, [x...]]."
  '(("formula" "a formula of one unknown")
   ("x" "the unknown. Optional")
   ("set" "where x can be, like interval(0, 1). Optional: all real numbers"))
  "unknown x; maximize(x*(10 - x))")

(define math:maximize (function (arguments) (find-best-value "maximize" arguments -1)))

; ---- Several unknowns ----

; The signs of the determinants of the top left corners tell the kind (Sylvester).
(define name-critical-point
  (function (matrix)
    (define size (count-items (rest matrix)))
    (define signs '())
    (define count 1)
    (while (<= count size)
      (define corner
        (build-list
          (map-items (function (row) (build-list (take-items count (rest row)))) (take-items count (rest matrix)))))
      (define value (find-real-value (math:det corner)))
      (set signs (prepend (if (= value nothing) 0 (if (> value 0) 1 (if (< value 0) -1 0))) signs))
      (set count (+ count 1)))
    (set signs (reverse-items signs))
    (define expected 1)
    (define alternates
      (not (has-item (function (sign) (do (set expected (- expected)) (not (= sign expected)))) signs)))
    (if (= (get-item-at signs (- size 1)) 0) "undecided"
    (if (not (has-item (function (sign) (not (= sign 1))) signs)) "minimum"
    (if alternates "maximum" "saddle")))))

(document 'critical_points "Optimization" "critical_points(formula, unknowns)" "Where every derivative is 0, with the kind of each point: \"minimum\" and \"maximum\" among the points around it, \"saddle\", or \"undecided\"."
  '(("formula" "a formula")
   ("unknowns" "a list, like [x, y]"))
  "unknown x, y; critical_points(x^3 - 3x + y^2, [x, y])")

(define math:critical_points
  (function (formula unknowns)
    (define names (expect-unknowns "critical_points" unknowns))
    (define slopes (map-items math:simplify (rest (math:gradient formula unknowns))))
    (define matrix (math:hessian formula unknowns))
    (define solutions
      (if (is-empty (rest names))
          (map-items (function (root) (list '[] (list '== (first names) root)))
            (rest (math:solve (first slopes) (first names))))
          (rest (math:solve (build-list (map-items (function (slope) (list '== slope 0)) slopes)) unknowns))))
    (define rows
      (map-items
        (function (solution)
          (define values
            (map-items
              (function (name)
                (define found (keep-items (function (equation) (= (get-second equation) name)) (rest solution)))
                (if (is-empty found)
                    (fail "the derivatives are 0 along a whole curve, not only at points"))
                (get-third (first found)))
              names))
          (if (has-item (function (value) (not (is-empty (list-variables value)))) values)
              (fail "the derivatives are 0 along a whole curve, not only at points"))
          (if (has-item (function (value) (= (find-real-value value) nothing)) values) nothing
              (do
                (define here matrix)
                (define height formula)
                (combine-items
                  (function (name value)
                    (set here (math:replace here name value))
                    (set height (math:replace height name value)))
                  names values)
                ; ln(-1) is not real, so nothing is critical there.
                (if (= (find-real-value height) nothing) nothing
                    (list '[] (build-list values) (name-critical-point here))))))
        solutions))
    (build-list (keep-items (function (row) (not (= row nothing))) rows))))
