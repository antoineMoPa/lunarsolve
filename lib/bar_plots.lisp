; Bar charts, drawn by the page (webui/src/plots/bar_view.ts).

(load "distributions.lisp")

(define maximum-bars 400)

(define build-bar-picture
  (function (name labels values)
    (define decimals
      (map-items
        (function (value)
          (define number (if (is-formula value) (approximate-formula value 12) nothing))
          (if (not (is-number number)) (fail name "needs numbers, got" (format-math value)))
          number)
        values))
    (if (is-empty decimals) (fail name "has nothing to draw"))
    (if (> (count-items decimals) maximum-bars) (fail name "draws up to 400 bars"))
    (list 'picture
      (list 'json-object "kind" "bars"
        "text" (join-texts "bars: "
                 (join-with ", "
                   (combine-items (function (label value) (join-texts label ": " (format-value value)))
                     (take-items 12 labels) (take-items 12 decimals)))
                 (if (> (count-items decimals) 12) "..." ""))
        "labels" labels "values" decimals))))

(document 'bar_plot "Plots" "bar_plot(rows)" "A bar for each number, or for each [name, number], like the rows of frequencies."
  '(("rows" "a list like [3, 1, 4], or [[\"a\", 3], [\"b\", 1]], or a distribution of whole numbers"))
  "bar_plot(frequencies([1, 2, 2, 3, 3, 3]))")

(define math:bar_plot
  (function (rows)
    (if (is-distribution rows) (set rows (list-distribution-rows rows)))
    (if (not (is-math-list rows)) (fail "bar_plot needs a list, like [3, 1, 4], got" (format-math rows)))
    (define items (rest rows))
    (define has-names (and (not (is-empty items)) (is-math-list (first items))))
    (define position 0)
    (define pairs
      (map-items
        (function (item)
          (set position (+ position 1))
          (if (not has-names) (list position item)
            (do
              (if (not (and (is-math-list item) (= (count-items item) 3)))
                  (fail "bar_plot needs rows of a name and a number, like [\"a\", 3], got" (format-math item)))
              (rest item))))
        items))
    (build-bar-picture "bar_plot" (map-items (function (pair) (format-math (first pair))) pairs) (map-items get-second pairs))))

; The probability of each whole number, where it is large enough to see.
(define list-distribution-rows
  (function (distribution)
    (if (not (is-discrete-distribution distribution))
        (fail "bar_plot needs whole numbers: for" (format-math distribution) "write plot(density(d, x))"))
    (define mean (approximate-formula (math:expectation distribution) 15))
    (define spread (approximate-formula (math:sqrt (find-distribution-variance distribution)) 15))
    (if (not (are-numbers mean spread)) (fail "bar_plot needs numbers in the distribution"))
    (define low (floor (- mean (* 4 spread))))
    (define high (- (floor (- (+ mean (* 4 spread) 1)))))
    (if (< low 0) (set low 0))
    (if (= (get-distribution-kind distribution) 'binomial_distribution)
        (if (> high (get-first-parameter distribution)) (set high (get-first-parameter distribution))))
    (if (> (- high low) maximum-bars) (fail "bar_plot draws up to 400 bars"))
    (build-list
      (map-items (function (index) (build-list (list (+ low index) (math:density distribution (+ low index)))))
        (count-to (+ (- high low) 1))))))

(document 'histogram "Plots" "histogram(data, bins)" "How many numbers of a list fall in each of equal intervals."
  '(("data" "a list of numbers")
    ("bins" "how many intervals. Optional: chosen from the size of the list"))
  "histogram(random_sample(normal(0, 1), 1000))")

(define math:histogram
  (function (data bins)
    (define values (if (is-math-list data) (rest data) '()))
    (if (< (count-items values) 2) (fail "histogram needs a list of at least 2 numbers"))
    (define numbers
      (floats (map-items
        (function (value)
          (define number (if (is-formula value) (approximate-formula value 15) nothing))
          (if (not (is-number number)) (fail "histogram needs numbers, got" (format-math value)))
          number)
        values)))
    (define count (if (= bins '([])) (choose-bin-count (count-items values)) bins))
    (if (not (and (is-integer count) (>= count 1) (<= count maximum-bars))) (fail "histogram needs from 1 to 400 bins"))
    (define low (floats-get-decimal numbers (floats-min-position numbers) 12))
    (define high (- (floats-get-decimal (floats-multiply -1 numbers) (floats-min-position (floats-multiply -1 numbers)) 12)))
    (if (= low high) (fail "histogram needs numbers that are not all equal"))
    (define step (/ (- high low) count))
    ; The largest number counts in the last interval.
    (define found (get-list-items (floats-to-list
      (floats-histogram numbers (floats (floats-range low (approximate-formula step 17) count) (+ high (* step 1/1000)))))))
    (define write-end (function (index) (format-value (approximate-formula (+ low (* step index)) 3))))
    (build-bar-picture "histogram"
      (map-items (function (index) (join-texts (write-end index) " to " (write-end (+ index 1)))) (count-to count))
      found)))

; Two times the cube root of the count (Rice).
(define choose-bin-count
  (function (size)
    (define count 1)
    (while (< (* count count count) (* 8 size)) (set count (+ count 1)))
    count))
