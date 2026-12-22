; Lists of measured numbers: reading them as floats, and tables from files.

(load "library.lisp")

; The numbers of a list, as floats. Blank cells must go first, because skipping them silently would
; shift one list against another.
(define read-data-floats
  (function (name data)
    (if (not (is-call-to '[] data)) (fail name "needs a list of numbers, got" (format-math data)))
    (if (is-empty (rest data)) (fail name "needs at least 1 number"))
    (floats
      (map-items
        (function (value)
          (if (= value nothing)
              (fail name "found a blank in the list. Take blanks out with [x for x in data if x != nothing]"))
          (define number (if (is-formula value) (approximate-formula value 17) nothing))
          (if (not (is-number number)) (fail name "needs numbers, got" (format-math value)))
          number)
        (rest data)))))

(define get-smallest-float (function (numbers) (floats-get-decimal numbers (floats-min-position numbers) 17)))
(define get-largest-float (function (numbers) (- 0 (get-smallest-float (floats-multiply -1 numbers)))))

(define get-largest-size
  (function (numbers) (get-largest-float (floats-map '(abs x) '(x) numbers))))

; nothing when the sum is not finite.
(define sum-floats
  (function (numbers) (floats-get-decimal (floats-sum-groups numbers (floats-count numbers)) 0 17)))
(define average-floats (function (numbers) (/ (sum-floats numbers) (floats-count numbers))))

; ---- Tables ----

(document 'load_table "Lists" "load_table(path)" "Reads a CSV file as a list of rows. Numbers are exact, and a blank cell is nothing. In the web page you can also paste cells from a spreadsheet. Not in the browser version."
  '(("path" "a file with commas, semicolons or tabs, relative to where lunarsolve runs"))
  "")

(define math:load_table (function (path) (load-table path)))

(document 'column "Lists" "column(table, name)" "One column of a table, without its title."
  '(("table" "a list of rows, where the first row can hold titles")
    ("name" "the title of the column, or its position from 1"))
  "column([[\"year\", \"sales\"], [2024, 120], [2025, 150]], \"sales\")")

(define math:column
  (function (table name)
    (define rows (get-list-items table))
    (if (or (is-empty rows) (has-item (function (row) (not (is-call-to '[] row))) rows))
        (fail "column needs a table, like [[\"year\", \"sales\"], [2024, 120]]"))
    (define titles (rest (first rows)))
    ; A first row without any number holds titles.
    (define has-titles
      (and (not (is-empty titles))
           (not (has-item (function (cell) (not (or (is-text cell) (= cell nothing)))) titles))))
    (define position name)
    (if (is-text name)
        (do
          (define index 0)
          (set position nothing)
          (map-items
            (function (title)
              (set index (+ index 1))
              (if (and (= position nothing) (= title name)) (set position index)))
            titles)
          (if (= position nothing)
              (fail (join-texts "the table has no column named " name ". It has "
                      (join-with ", " (map-items (function (title) (format-math title)) titles)))))))
    (if (not (and (is-integer position) (>= position 1))) (fail "column needs a title or a position from 1, got" (format-math name)))
    (define values
      (map-items
        ; Rows can end early, as in a triangle.
        (function (row) (if (< (count-items row) (+ position 1)) nothing (get-item-at row position)))
        (if has-titles (rest rows) rows)))
    (if (not (has-item (function (value) (not (= value nothing))) values))
        (fail "the table has nothing in column" (format-math name)))
    (build-list values)))
