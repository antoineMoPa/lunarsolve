; regression(rows, ys, [x1, x2], kind): how an amount depends on several others, as a formula.
;
; Least squares, with new weights each round: a generalized linear model. The logarithm of the
; average is a line for "poisson", "gamma" and "tweedie", so each factor multiplies the result.

(load "data_values.lisp")

(define regression-rounds 100)
(define regression-digits 8)
(define maximum-regression-factors 30)
(define smallest-regression-pivot 1/1000000000)

; The variance grows like average^power.
(define regression-powers '(("poisson" 1) ("gamma" 2) ("tweedie" 3/2)))
(define regression-kinds '("linear" "poisson" "gamma" "tweedie" "logistic"))

(document 'regression "Statistics" "regression(rows, ys, unknowns, kind, weights)" "The formula that predicts y best from several numbers. For counts take \"poisson\", for positive amounts \"gamma\", for amounts that are often 0 \"tweedie\", for a probability \"logistic\"."
  '(("rows" "one list of numbers for each y, or a plain list for one unknown")
    ("ys" "what to predict: a list of numbers")
    ("unknowns" "names for the formula, like [x1, x2], or numbers to predict from")
    ("kind" "Optional: \"linear\", \"poisson\", \"gamma\", \"tweedie\" or \"logistic\"")
    ("weights" "Optional: how much each row counts, like hours when y is a rate per hour"))
  "unknown x; regression([0, 1, 2, 3], [1, 3, 4, 9], x, \"poisson\")")

(define math:regression
  (function (arguments)
    (define name "regression")
    (define size (count-items arguments))
    (if (or (< size 3) (> size 5))
        (fail "write regression(rows, ys, unknowns) or regression(rows, ys, unknowns, \"poisson\")"))
    (define unknowns (get-third arguments))
    (define places (if (is-call-to '[] unknowns) (rest unknowns) (list unknowns)))
    (define kind (if (> size 3) (get-item-at arguments 3) "linear"))
    (if (not (contains-item regression-kinds kind)) (fail name "knows the kinds" (join-with ", " regression-kinds)))
    (define ys (read-data-floats name (get-second arguments)))
    (define count (floats-count ys))
    (define columns (read-regression-columns name (first arguments) (count-items places) count))
    (define weights
      (if (< size 5) (floats-add 1 (floats-multiply 0 ys)) (read-data-floats name (get-item-at arguments 4))))
    (if (not (= (floats-count weights) count)) (fail name "needs one weight per y"))
    (if (< (get-smallest-float weights) 0) (fail name "needs weights from 0 up"))
    (check-regression-target name kind ys)
    ; Columns with average 0 and spread 1 keep the equations accurate.
    (define averages (map-items average-floats columns))
    (define spreads
      (combine-items
        (function (column average)
          (define width (find-population-spread column))
          (if (= width 0) (fail name "needs unknowns that change from row to row: one column is always"
                                (format-math (approximate-formula average 6))))
          width)
        columns averages))
    (define scaled
      (prepend (floats-add 1 (floats-multiply 0 ys))
        (map-items
          (function (index)
            (floats-multiply (/ 1 (get-item-at spreads index))
              (floats-add (- 0 (get-item-at averages index)) (get-item-at columns index))))
          (count-to (count-items columns)))))
    (define solution (fit-weighted-rounds name kind scaled ys weights))
    ; Rounding leaves dust where a coefficient is 0.
    (define size-of-line (fold-items + 0 (map-items get-size solution)))
    (define clean-dust (function (value) (if (< (get-size value) (* size-of-line 1/1000000000000)) 0 value)))
    (define slopes
      (combine-items (function (value width) (/ (clean-dust value) width)) (rest solution) spreads))
    (define line
      (approximate-formula
        (clean-dust (- (first solution) (fold-items + 0 (combine-items * slopes averages)))) regression-digits))
    (combine-items
      (function (slope place)
        (set line (add line (multiply (approximate-formula slope regression-digits) (expect-formula place)))))
      slopes places)
    (define prediction (if (= kind "linear") line (if (= kind "logistic") (math:sigmoid line) (math:exp line))))
    (if (is-empty (list-variables prediction)) (approximate-formula prediction regression-digits) prediction)))

; One floats per unknown.
(define read-regression-columns
  (function (name rows width count)
    (define items (get-list-items rows))
    (if (not (= (count-items items) count))
        (fail name (join-texts "needs one row per y, got " (format-value (count-items items)) " rows and " (format-value count) " ys")))
    (if (> width maximum-regression-factors) (fail name "works with up to 30 unknowns"))
    (if (<= count width) (fail name "needs more rows than unknowns"))
    (define is-plain (not (is-call-to '[] (first items))))
    (if (and is-plain (= width 1)) (list (read-data-floats name rows))
        (do
          (if (has-item (function (row) (not (and (is-call-to '[] row) (= (count-items (rest row)) width)))) items)
              (fail name "needs rows with one number per unknown:" width))
          (map-items
            (function (index) (read-data-floats name (build-list (map-items (function (row) (get-item-at row (+ index 1))) items))))
            (count-to width))))))

(define check-regression-target
  (function (name kind ys)
    (define low (get-smallest-float ys))
    (if (and (= kind "gamma") (<= low 0)) (fail "a gamma regression needs ys above 0. With zeros, take \"tweedie\""))
    (if (and (or (= kind "poisson") (= kind "tweedie")) (< low 0)) (fail (join-texts "a " kind " regression needs ys from 0 up")))
    (if (and (= kind "logistic") (or (< low 0) (> (get-largest-float ys) 1)))
        (fail "a logistic regression needs ys from 0 to 1"))
    (if (and (not (= kind "linear")) (= (get-largest-float ys) 0)) (fail name "needs a y above 0"))
    (if (and (= kind "logistic") (= low 1)) (fail name "needs a y below 1"))))

; Coefficients as decimals, the constant first.
(define fit-weighted-rounds
  (function (name kind columns ys weights)
    (if (= kind "linear") (return (solve-weighted-squares name columns ys weights)))
    (define is-logistic (= kind "logistic"))
    (define power (if is-logistic 0 (find-text-for kind regression-powers)))
    (define mean (average-floats ys))
    ; The first averages lie between each y and the mean.
    (define line
      (floats-map (if is-logistic '(+ (ln (+ y 1/2)) (* -1 (ln (+ 3/2 (* -1 y))))) (list 'ln (list '* 1/2 (list '+ 'y mean)))) '(y) ys))
    (define average-formula (if is-logistic '(sigmoid z) '(exp z)))
    (define coefficients nothing)
    (define round 0)
    (define change 1)
    (while (> change 1/10000000000)
      (set round (+ round 1))
      (if (> round regression-rounds) (fail name "did not settle on this data"))
      (define fitted (floats-map average-formula '(z) line))
      (define bends (if is-logistic (floats-map '(* m (+ 1 (* -1 m))) '(m) fitted) fitted))
      (define targets (floats-map '(+ z (* (+ y (* -1 m)) (^ b -1))) '(z y m b) line ys fitted bends))
      (define round-weights
        (floats-multiply weights
          (if is-logistic bends (floats-map (list '^ 'm (- 2 power)) '(m) fitted))))
      (define found (solve-weighted-squares name columns targets round-weights))
      (set change
        (if (= coefficients nothing) 1
            (fold-items (function (largest gap) (if (> gap largest) gap largest)) 0
              (combine-items (function (new old) (/ (get-size (- new old)) (+ 1 (get-size new)))) found coefficients))))
      (set coefficients found)
      (set line (floats-multiply 0 ys))
      (combine-items (function (value column) (set line (floats-add line (floats-multiply value column)))) found columns)
      (if (> (get-largest-size line) (if is-logistic 30 600))
          (fail name (if is-logistic "finds no best curve: the unknowns separate the 0s from the 1s completely"
                         "did not settle on this data"))))
    coefficients))

; The normal equations X'WX b = X'Wy
(define solve-weighted-squares
  (function (name columns targets weights)
    (define weighted (map-items (function (column) (floats-multiply weights column)) columns))
    (define rows
      (map-items (function (left) (map-items (function (right) (sum-floats (floats-multiply left right))) columns)) weighted))
    (check-independent-columns name rows)
    (define solution
      (solve-linear-system rows (map-items (function (column) (sum-floats (floats-multiply column targets))) weighted)))
    (map-items (function (index) (floats-get-decimal solution index 17)) (count-to (count-items columns)))))

; Eliminates each column in turn. What stays on the diagonal shows how much a column adds to the
; ones before.
(define check-independent-columns
  (function (name rows)
    (define scales (map-items (function (index) (get-item-at (get-item-at rows index) index)) (count-to (count-items rows))))
    (while (not (is-empty rows))
      (define pivot (first (first rows)))
      (if (<= pivot (* smallest-regression-pivot (first scales)))
          (fail name "cannot tell some unknowns apart: one column follows from the others"))
      (define head (rest (first rows)))
      (set rows
        (map-items
          (function (row)
            (define factor (/ (first row) pivot))
            (combine-items (function (value above) (approximate-formula (- value (* factor above)) 17)) (rest row) head))
          (rest rows)))
      (set scales (rest scales)))))
