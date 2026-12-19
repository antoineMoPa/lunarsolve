; Spread, correlation, quantiles, and curves through points. Everything stays exact.

(load "list_tools.lisp")
(load "matrices.lisp")

; ---- Spread ----

(define find-average
  (function (values) (divide (fold-items add 0 values) (count-items values))))

; The sum of (x - mean of x)*(y - mean of y)
(define sum-centered-products
  (function (left right)
    (define left-average (find-average left))
    (define right-average (find-average right))
    (fold-items add 0
      (combine-items
        (function (x y) (multiply (subtract x left-average) (subtract y right-average)))
        left right))))

(define expect-sample
  (function (name items smallest)
    (if (not (is-call-to '[] items)) (fail name "needs a list of numbers, got" (format-math items)))
    (define values (map-items expect-formula (get-list-items items)))
    (if (< (count-items values) smallest)
        (fail name (join-texts "needs at least " (format-value smallest) (if (= smallest 1) " item" " items"))))
    values))

(document 'variance "Statistics" "variance(list)" "How far items are from their mean, squared. For a sample: divides by n - 1. For a whole population, use population_variance. Also works on a distribution."
  '(("list" "a list of 2 numbers or more, or a distribution like normal(0, 1)"))
  "variance([2, 4, 4, 4, 5, 5, 7, 9])")

(define math:variance
  (function (items)
    (if (is-distribution items) (return (find-distribution-variance items)))
    (define values (expect-sample "variance" items 2))
    (divide (sum-centered-products values values) (- (count-items values) 1))))

(document 'population_variance "Statistics" "population_variance(list)" "The variance when the list is the whole population: divides by n."
  '(("list" "a list of numbers"))
  "population_variance([2, 4, 4, 4, 5, 5, 7, 9])")

(define math:population_variance
  (function (items)
    (define values (expect-sample "population_variance" items 1))
    (divide (sum-centered-products values values) (count-items values))))

(document 'standard_deviation "Statistics" "standard_deviation(list)" "The square root of variance(list), which divides by n - 1. Also works on a distribution."
  '(("list" "a list of 2 numbers or more, or a distribution"))
  "standard_deviation([1, 2, 3, 4, 5])")

(define math:standard_deviation (function (items) (math:sqrt (math:variance items))))

(document 'population_deviation "Statistics" "population_deviation(list)" "The square root of population_variance(list), which divides by n."
  '(("list" "a list of numbers"))
  "population_deviation([2, 4, 4, 4, 5, 5, 7, 9])")

(define math:population_deviation (function (items) (math:sqrt (math:population_variance items))))

; ---- Two lists ----

(define expect-paired-samples
  (function (name left right)
    (define a (expect-sample name left 2))
    (define b (expect-sample name right 2))
    (if (not (= (count-items a) (count-items b))) (fail name "needs two lists of the same length"))
    (list a b)))

(document 'covariance "Statistics" "covariance(xs, ys)" "How two lists vary together. Divides by n - 1, like variance."
  '(("xs" "a list of numbers")
   ("ys" "a list of the same length"))
  "covariance([1, 2, 3], [2, 4, 7])")

(define math:covariance
  (function (xs ys)
    (define pair (expect-paired-samples "covariance" xs ys))
    (divide (sum-centered-products (first pair) (get-second pair)) (- (count-items (first pair)) 1))))

(document 'correlation "Statistics" "correlation(xs, ys)" "From -1 to 1: how close the points are to a line (Pearson)."
  '(("xs" "a list of numbers that are not all equal")
   ("ys" "a list of the same length"))
  "correlation([1, 2, 3], [2, 4, 7])")

(define math:correlation
  (function (xs ys)
    (define pair (expect-paired-samples "correlation" xs ys))
    (define a (first pair))
    (define b (get-second pair))
    (define spread (multiply (sum-centered-products a a) (sum-centered-products b b)))
    (if (= spread 0) (fail "correlation needs lists whose items are not all equal"))
    (divide (sum-centered-products a b) (math:sqrt spread))))

; ---- Quantiles and frequencies ----

(document 'quantile "Statistics" "quantile(list, p)" "The value with a share p of the items below it, on a line between neighbors. quantile(list, 1/2) is the median. Also works on a distribution."
  '(("list" "a list of real numbers, or a distribution")
   ("p" "a number from 0 to 1"))
  "quantile([1, 2, 3, 4], 1/4)")

(define math:quantile
  (function (items p)
    (if (not (and (is-number p) (>= p 0) (<= p 1)))
        (fail "quantile needs a share from 0 to 1, got" (format-math p)))
    (if (is-distribution items) (return (find-distribution-quantile items p)))
    (define sorted (sort-math-items "quantile" (expect-sample "quantile" items 1)))
    (define position (* p (- (count-items sorted) 1)))
    (define whole (floor position))
    (define from (drop-items whole sorted))
    (if (= position whole) (first from)
        (add (first from) (multiply (- position whole) (subtract (get-second from) (first from)))))))

(document 'frequencies "Statistics" "frequencies(list)" "How often each item appears, as [item, count] pairs. Numbers come sorted."
  '(("list" "a list of any values"))
  "frequencies([3, 1, 3, 2, 3])")

(define math:frequencies
  (function (items)
    (define values (get-list-items items))
    (if (not (has-item (function (value) (not (is-number value))) values))
        (set values (sort-items (function (a b) (< a b)) values)))
    ; Newest first. Sorted numbers only need a look at the first pair.
    (define pairs '())
    (map-items
      (function (value)
        (if (and (not (is-empty pairs)) (= (first (first pairs)) value))
            (set pairs (prepend (list value (+ 1 (get-second (first pairs)))) (rest pairs)))
        (if (and (not (is-number value)) (has-item (function (pair) (= (first pair) value)) pairs))
            (set pairs
              (map-items (function (pair) (if (= (first pair) value) (list value (+ 1 (get-second pair))) pair)) pairs))
            (set pairs (prepend (list value 1) pairs)))))
      values)
    (build-matrix (reverse-items pairs))))

; ---- Curves through points ----

(define expect-data-points
  (function (name points)
    (define pairs
      (map-items
        (function (point)
          (if (not (and (is-vector point) (= (count-vector-items point) 2) (are-all-numbers (list (rest point)))))
              (fail name "needs points like [[0, 1], [1, 3]], got" (format-math point)))
          (rest point))
        (get-list-items points)))
    (if (is-empty pairs) (fail name "needs at least 1 point"))
    pairs))

(define count-different-values
  (function (values) (count-items (merge-roots '() values))))

; c0 + c1*x + c2*x^2 + ...
(define build-curve-formula
  (function (coefficients x)
    (define total 0)
    (define power 0)
    (map-items
      (function (value)
        (set total (add total (multiply value (raise x power))))
        (set power (+ power 1)))
      coefficients)
    total))

; The normal equations: sums of x^(row + column) on the left, and of y*x^row on the right.
(define fit-polynomial-to-points
  (function (name points degree x)
    (define pairs (expect-data-points name points))
    (define different (count-different-values (map-items first pairs)))
    (if (<= different degree)
        (fail name (join-texts "needs points with at least " (format-value (+ degree 1)) " different x, got " (format-value different))))
    (define sum-of-powers
      (function (power with-y)
        (fold-items
          (function (total pair)
            (+ total (* (if (= power 0) 1 (raise-number (first pair) power)) (if with-y (get-second pair) 1))))
          0 pairs)))
    (define sums (map-items (function (power) (sum-of-powers power false)) (count-to (+ 1 (* 2 degree)))))
    (define matrix
      (build-matrix
        (map-items (function (row) (take-items (+ degree 1) (drop-items row sums))) (count-to (+ degree 1)))))
    (define target (build-list (map-items (function (row) (sum-of-powers row true)) (count-to (+ degree 1)))))
    (build-curve-formula (get-list-items (solve-linear-matrix matrix target)) (expect-formula x))))

(document 'linear_fit "Statistics" "linear_fit(points, x)" "The line closest to the points, by least squares, as a formula of x. With a number for x, it predicts y there."
  '(("points" "a list of points [x, y]")
   ("x" "an unknown, or a number"))
  "unknown x; linear_fit([[0, 1], [1, 2], [2, 4]], x)")

(define math:linear_fit
  (function (points x) (fit-polynomial-to-points "linear_fit" points 1 x)))

(document 'polynomial_fit "Statistics" "polynomial_fit(points, degree, x)" "The polynomial of this degree closest to the points, by least squares."
  '(("points" "a list of points [x, y]")
   ("degree" "a whole number from 0 to 12")
   ("x" "an unknown, or a number"))
  "unknown x; polynomial_fit([[0, 1], [1, 2], [2, 4], [3, 9]], 2, x)")

(define math:polynomial_fit
  (function (points degree x)
    (if (not (and (is-integer degree) (>= degree 0) (<= degree 12)))
        (fail "polynomial_fit needs a degree from 0 to 12, got" (format-math degree)))
    (fit-polynomial-to-points "polynomial_fit" points degree x)))

(document 'interpolate "Statistics" "interpolate(points, x)" "The polynomial of lowest degree that goes through every point."
  '(("points" "a list of up to 30 points [x, y] with different x")
   ("x" "an unknown, or a number"))
  "unknown x; interpolate([[0, 1], [1, 2], [2, 5]], x)")

; Newton: each point adds one term that is 0 at the points before.
(define math:interpolate
  (function (points x)
    (define pairs (expect-data-points "interpolate" points))
    (if (> (count-items pairs) 30) (fail "interpolate works on up to 30 points"))
    (if (< (count-different-values (map-items first pairs)) (count-items pairs))
        (fail "interpolate needs points with different x"))
    ; Both are coefficients from the power 0 up. zeros-product is 0 at the points seen so far.
    (define curve '(0))
    (define zeros-product '(1))
    (map-items
      (function (pair)
        (define at (first pair))
        (define factor
          (/ (- (get-second pair) (evaluate-polynomial curve at)) (evaluate-polynomial zeros-product at)))
        (if (< (count-items curve) (count-items zeros-product)) (set curve (join-lists curve '(0))))
        (set curve (combine-items (function (a b) (+ a (* factor b))) curve zeros-product))
        ; times (x - at)
        (set zeros-product
          (combine-items (function (a b) (- a (* at b))) (prepend 0 zeros-product) (join-lists zeros-product '(0)))))
      pairs)
    (build-curve-formula curve (expect-formula x))))
