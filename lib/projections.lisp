; Groups that started at different times and still grow: complete each row from how the older rows
; grew (the chain ladder method), with its error (Mack, 1993).
;
; Each row is one group: its running total after 1, 2, 3... periods. Newer rows are shorter.

(load "library.lisp")

; Rows as lists of numbers. Blanks may end a row, as in a table from a spreadsheet.
(define read-growing-rows
  (function (name rows)
    (define lists
      (map-items
        (function (row)
          (if (not (is-call-to '[] row)) (fail name "needs a list of rows, like [[10, 15, 18], [12, 19], [11]]"))
          (define items (reverse-items (rest row)))
          (while (and (not (is-empty items)) (= (first items) nothing)) (set items (rest items)))
          (if (is-empty items) (fail name "found an empty row"))
          (map-items
            (function (item)
              (if (= item nothing) (fail name "found a blank before the end of a row"))
              (if (not (is-number item)) (fail name "needs numbers, got" (format-math item)))
              item)
            (reverse-items items)))
        (get-list-items rows)))
    (if (is-empty lists) (fail name "needs at least 1 row"))
    lists))

(define count-longest-row
  (function (lists) (fold-items (function (most row) (if (> (count-items row) most) (count-items row) most)) 0 lists)))

; The rows that go past a column, from 0
(define keep-rows-past
  (function (lists column) (keep-items (function (row) (> (count-items row) (+ column 1))) lists)))

(define sum-column
  (function (lists column) (fold-items + 0 (map-items (function (row) (get-item-at row column)) lists))))

(define list-growth-factors
  (function (name lists)
    (map-items
      (function (column)
        (define longer (keep-rows-past lists column))
        (define before (sum-column longer column))
        (if (<= before 0) (fail name "needs totals above 0 in column" (+ column 1)))
        (/ (sum-column longer (+ column 1)) before))
      (count-to (- (count-longest-row lists) 1)))))

(define complete-growing-row
  (function (row factors)
    (define last-value (get-last-item row))
    (join-lists row
      (map-items (function (factor) (do (set last-value (* last-value factor)) last-value))
        (drop-items (- (count-items row) 1) factors)))))

(document 'growth_factors "Statistics" "growth_factors(rows)" "How much running totals grow from each period to the next, over all the rows that got that far."
  '(("rows" "one row per group: its running total after 1, 2, 3... periods. Newer groups have shorter rows"))
  "growth_factors([[100, 150, 165], [110, 170], [120]])")

(define math:growth_factors
  (function (rows) (build-list (list-growth-factors "growth_factors" (read-growing-rows "growth_factors" rows)))))

(document 'complete_rows "Statistics" "complete_rows(rows)" "Projects each short row to the end, as the older rows grew (chain ladder). The last column holds the final totals."
  '(("rows" "one row per group: its running total after 1, 2, 3... periods. Newer groups have shorter rows"))
  "complete_rows([[100, 150, 165], [110, 170], [120]])")

(define math:complete_rows
  (function (rows)
    (define lists (read-growing-rows "complete_rows" rows))
    (define factors (list-growth-factors "complete_rows" lists))
    (build-list (map-items (function (row) (build-list (complete-growing-row row factors))) lists))))

; How unevenly the rows grew in each period: Mack's sigma^2. A period seen only once takes its value
; from the two before.
(define list-growth-variances
  (function (lists factors)
    (define newest-first '())
    (define column -1)
    (map-items
      (function (factor)
        (set column (+ column 1))
        (define longer (keep-rows-past lists column))
        (define variance
          (if (> (count-items longer) 1)
              (/ (fold-items + 0
                   (map-items
                     (function (row)
                       (define gap (- (/ (get-item-at row (+ column 1)) (get-item-at row column)) factor))
                       (* (get-item-at row column) gap gap))
                     longer))
                 (- (count-items longer) 1))
              (do
                (if (< (count-items newest-first) 2)
                    (fail "projection_errors needs at least 4 periods, and one row less in each"))
                (define last-one (first newest-first))
                (define one-before (get-second newest-first))
                (define smallest (if (< last-one one-before) last-one one-before))
                (define extended (if (= one-before 0) 0 (/ (* last-one last-one) one-before)))
                (if (< extended smallest) extended smallest))))
        (set newest-first (prepend variance newest-first)))
      factors)
    (reverse-items newest-first)))

(document 'projection_errors "Statistics" "projection_errors(rows)" "The standard error of each final total of complete_rows, and the one of their sum: [[error of each row], error of the sum] (Mack's method)."
  '(("rows" "at least 4 rows of running totals, like for complete_rows"))
  "projection_errors([[100, 150, 165, 168], [110, 170, 186], [120, 175], [130]])")

(define math:projection_errors
  (function (rows)
    (define name "projection_errors")
    (define lists (read-growing-rows name rows))
    (if (has-item (function (row) (has-item (function (value) (<= value 0)) row)) lists) (fail name "needs totals above 0"))
    (define factors (list-growth-factors name lists))
    (define variances (list-growth-variances lists factors))
    ; sigma^2/f^2 for each period, and the totals its factor comes from
    (define shares (combine-items (function (variance factor) (/ variance (* factor factor))) variances factors))
    (define bases (map-items (function (column) (sum-column (keep-rows-past lists column) column)) (count-to (count-items factors))))
    (define completed (map-items (function (row) (complete-growing-row row factors)) lists))
    (define sum-periods
      (function (start measure)
        (fold-items + 0
          (map-items (function (column) (if (< column start) 0 (* (get-item-at shares column) (measure column))))
            (count-to (count-items factors))))))
    (define squares
      (combine-items
        (function (row full)
          (define final (get-last-item full))
          (* final final
            (sum-periods (- (count-items row) 1)
              (function (column) (+ (/ 1 (get-item-at full column)) (/ 1 (get-item-at bases column)))))))
        lists completed))
    ; Rows share the same factors, so their errors go together.
    (define together 0)
    (define left-lengths (map-items count-items lists))
    (define finals (map-items get-last-item completed))
    (while (not (is-empty finals))
      (combine-items
        (function (length final)
          (define start (- (if (> length (first left-lengths)) length (first left-lengths)) 1))
          (set together
            (+ together (* 2 (first finals) final (sum-periods start (function (column) (/ 1 (get-item-at bases column))))))))
        (rest left-lengths) (rest finals))
      (set left-lengths (rest left-lengths))
      (set finals (rest finals)))
    (define measure-error
      (function (square) (floats-get-decimal (floats-map '(^ x 1/2) '(x) (floats square)) 0 10)))
    (build-list
      (list (build-list (map-items measure-error squares)) (measure-error (+ (fold-items + 0 squares) together))))))
