; find_minimum(formula, [x, y], [1, 1]): the smallest value around a start, in decimals.
;
; Newton's method with the exact derivatives. Each round tries several lengths of step, from a full
; Newton step to a short one straight down, and keeps the best (Levenberg and Marquardt).
;
; Slopes jump in the corners of abs, relu, min and max, and Newton's method gets stuck there. So it
; first searches with rounded corners, then makes them sharper and searches again from there.

(load "numeric.lisp")
(load "vector_calculus.lisp")
(load "data_values.lisp")

(define minimum-search-rounds 300)
(define minimum-search-digits 7)
; The rounding of corners takes one of the 9 places of map-formula-over-vectors.
(define maximum-search-unknowns 8)
; No round numbers: a damping of 1 would cancel a bend of -1.
(define step-dampings '(1/1000000000000 1/1000000 1/1000 1/31 17/16 31 1009 1000003 1000000007))
(define corner-roundings (map-items (function (power) (/ 1 (raise-number 4 (+ power 1)))) (count-to 18)))
(define neighbor-distances '(1/10 -1/10 1/1000 -1/1000 1/100000 -1/100000))

(document 'find_minimum "Numeric" "find_minimum(formula, unknowns, start)" "The lowest point around a start, in decimals: [value, [x, y...]]. For the largest value, take the minimum of -formula. minimize is exact, for one unknown."
  '(("formula" "a formula")
    ("unknowns" "a list of up to 8, like [x, y]")
    ("start" "a list with one number per unknown. The formula needs a value there"))
  "unknown x, y; find_minimum((x - 1)^2 + exp(y) - y, [x, y], [0, 1])")

(define math:find_minimum
  (function (formula unknowns start)
    (define name "find_minimum")
    (define names (expect-unknowns name unknowns))
    (define size (count-items names))
    (if (> size maximum-search-unknowns) (fail name "works with up to 8 unknowns"))
    (if (not (and (is-call-to '[] start) (= (count-items (rest start)) size)))
        (fail name "needs a start with one number per unknown, like [0, 1]"))
    (define others
      (keep-items (function (unknown) (not (contains-item names unknown))) (list-variables (expect-formula formula))))
    (if (not (is-empty others)) (fail name "has no start for" (format-math (first others))))
    (define point (map-items (function (value) (read-numeric-argument name "each start" value)) (rest start)))
    (if (= (measure-at-point formula names point) nothing) (fail name "needs a start where the formula has a real value"))
    (define rounding (math:make_hidden_unknown "rounding"))
    (define smooth (round-corners formula rounding))
    (define slopes (list-derivatives smooth names))
    (define curvatures (map-items (function (slope) (list-derivatives slope names)) slopes))
    (map-items
      (function (width)
        (set point (search-smooth-minimum (list smooth slopes curvatures) (join-lists names (list rounding)) point width)))
      (if (= smooth formula) '(0) corner-roundings))
    (define round-result
      (function (number) (if (< (get-size number) 1/10000000000) 0 (approximate-formula number minimum-search-digits))))
    (build-list
      (list (round-result (measure-at-point formula names point)) (build-list (map-items round-result point))))))

(define list-derivatives
  (function (formula names) (map-items (function (name) (math:simplify (math:derive formula name))) names)))

; abs(u) -> sqrt(u^2 + r^2), and relu(u) is half of u + abs(u).
(define round-corners
  (function (formula rounding)
    (if (or (not (is-list formula)) (is-empty (list-variables formula))) formula
        (do
          (define parts (map-items (function (part) (round-corners part rounding)) (rest formula)))
          (define build-round-size
            (function (inside) (math:sqrt (add (multiply inside inside) (multiply rounding rounding)))))
          (if (is-call-to 'abs formula) (build-round-size (first parts))
          (if (is-call-to 'relu formula) (divide (add (first parts) (build-round-size (first parts))) 2)
              (math:simplify (prepend (first formula) parts))))))))

(define measure-at-point
  (function (formula names point)
    (floats-get-decimal (map-formula-over-vectors formula names (map-items floats point)) 0 17)))

; parts: the formula, its derivatives, and theirs. The last name is the rounding of the corners.
(define search-smooth-minimum
  (function (parts names point width)
    (define name "find_minimum")
    (define formula (first parts))
    (define place-all (function (point) (join-lists point (list width))))
    (define measure-here (function (formula) (measure-at-point formula names (place-all point))))
    (define value (measure-here formula))
    ; Rounding noise is not a way down.
    (define smallest-gain (approximate-formula (/ (+ (get-size value) 1/1000000000000) 1000000000000000) 17))
    (define round 0)
    (define is-done false)
    (while (not is-done)
      (if (>= round minimum-search-rounds)
          (fail name "did not settle. Try another start, or look at the edge of where the formula is real"))
      (set round (+ round 1))
      (define slope (map-items measure-here (get-second parts)))
      (define rows (map-items (function (row) (map-items measure-here row)) (get-third parts)))
      (define best
        (if (contains-item (fold-items join-lists slope rows) nothing) nothing
            (find-best-step formula names point width value slope rows)))
      (define gain (if (= best nothing) 0 (- value (first best))))
      ; A last step that gains little still makes the point more accurate.
      (if (<= gain (if (> gain (/ (get-size value) 10)) 0 smallest-gain))
          (do
            (define neighbor (find-lower-neighbor formula names point width (- value smallest-gain)))
            (if (= neighbor nothing) (set is-done true) (set best neighbor))))
      (if (not (= best nothing))
          (do
            (set value (first best))
            (set point (get-second best))
            (if (or (has-item (function (place) (> (get-size place) 1000000000000)) point)
                    (< value -1000000000000000000000000000000))
                (fail name "finds no lowest point: the formula keeps falling")))))
    point))

; (value point) after the best step down, or nothing.
(define find-best-step
  (function (formula names point width value slope rows)
    (define scale
      (fold-items (function (largest bend) (if (> (get-size bend) largest) (get-size bend) largest)) 0
        (fold-items join-lists '() rows)))
    ; Without any bend, the step is the slope itself.
    (if (= scale 0) (set scale 1))
    (define target (floats-multiply (/ -1 scale) (floats slope)))
    (define places
      (map-items
        (function (damping)
          (define index -1)
          (define step
            (solve-linear-system
              (map-items
                (function (row)
                  (set index (+ index 1))
                  (define diagonal index)
                  (floats-add (floats-multiply (/ 1 scale) (floats row))
                    (floats (map-items (function (column) (if (= column diagonal) damping 0)) (count-to (count-items point))))))
                rows)
              target))
          (floats-add (floats point) step))
        step-dampings))
    (pick-lowest-place formula names places width
      (- value (* (+ (get-size value) 1/1000000000000000) 1/1000000000000000)))))

; At the top of a hill the slope is 0 too, but a neighbor is lower.
(define find-lower-neighbor
  (function (formula names point width limit)
    (define places '())
    (map-items
      (function (index)
        (map-items
          (function (distance)
            (define column -1)
            (set places
              (prepend
                (floats (map-items
                  (function (place)
                    (set column (+ column 1))
                    (if (= column index) (+ place (* distance (+ 1 (get-size place)))) place))
                  point))
                places)))
          neighbor-distances))
      (count-to (count-items point)))
    (pick-lowest-place formula names places width limit)))

; The place with the lowest value below limit, as (value point), or nothing.
(define pick-lowest-place
  (function (formula names places width limit)
    (define size (- (count-items names) 1))
    (define columns
      (map-items
        (function (index) (floats-join (map-items (function (place) (floats-slice place index (+ index 1))) places)))
        (count-to size)))
    (define heights (map-formula-over-vectors formula names (join-lists columns (list (floats width)))))
    (define best nothing)
    (map-items
      (function (index)
        (define height (floats-get-decimal heights index 17))
        (if (and (not (= height nothing)) (< height limit)) (do (set limit height) (set best index))))
      (count-to (count-items places)))
    (if (= best nothing) nothing
        (list limit (map-items (function (column) (floats-get-decimal column best 17)) columns)))))
