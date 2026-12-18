; Cellular automata and the bit explorer. Rows are packed floats (crates/kernels/src/floats.rs);
; bitplot's formula becomes GLSL with compile-integer-glsl (crates/plotting/src/integer_glsl.rs).
;
;   automaton(30)                   an elementary rule (0 to 255) from one live cell: an image
;   automaton(110, 201, 100)        width 201, 100 steps
;   life("glider")                  Game of Life, drawn and animated by the page
;   life([[0, 1, 0], [0, 0, 1], [1, 1, 1]], "B3/S23")
;   bitplot(mod(xor(i, j), j // i) < 1)   a condition on the pixel (i, j) and the time t
;   bitplot(xor(i, j) < 20, 0, 0, 256)     also where to start looking, and how much

(define default-automaton-width 201)
(define default-automaton-steps 100)
(define maximum-automaton-side 2000)

(define build-zero-floats (function (count) (floats-range 0 0 count)))

(define expect-whole-number-between
  (function (name value minimum maximum)
    (if (not (and (is-integer value) (>= value minimum) (<= value maximum)))
        (fail name "must be a whole number from" (format-value minimum) "to" (format-value maximum)
              ", got" (format-math value)))
    value))

; Bit n of the rule is the new cell for the neighbourhood n: (left self right) read as 3 bits.
(define build-rule-table
  (function (rule)
    (define bits '())
    (while (< (count-items bits) 8)
      (define half (floor (/ rule 2)))
      (set bits (prepend (- rule (* 2 half)) bits))
      (set rule half))
    (floats (reverse-items bits))))

; Rows of 0 and 1 as floats, the first with one live cell in the middle. Cells past the edges
; are dead.
(define build-automaton-rows
  (function (rule width steps)
    (define table (build-rule-table rule))
    (define middle (floor (/ width 2)))
    (define row (floats (build-zero-floats middle) 1 (build-zero-floats (- width middle 1))))
    (define rows '())
    (define step 0)
    (while (< step steps)
      (set rows (prepend row rows))
      (define padded (floats 0 row 0))
      (define neighbourhoods
        (floats-map '(+ (* 4 left) (* 2 self) right) '(left self right)
                    (floats-slice padded 0 width) (floats-slice padded 1 (+ width 1))
                    (floats-slice padded 2 (+ width 2))))
      (set row (floats-select table neighbourhoods))
      (set step (+ step 1)))
    (reverse-items rows)))

(document 'automaton "Plots" "automaton(rule, width, steps)" "A Wolfram elementary automaton from one cell, as an image."
  '(("rule" "the rule, 0 to 255")
   ("width" "cells per row. Optional")
   ("steps" "how many rows. Optional"))
  "automaton(30)")

(define math:automaton
  (function (arguments)
    (if (or (< (count-items arguments) 1) (> (count-items arguments) 3))
        (fail "write automaton(rule), automaton(rule, width) or automaton(rule, width, steps)"))
    (define rule (expect-whole-number-between "the rule" (first arguments) 0 255))
    (define width
      (expect-whole-number-between "the width"
        (if (> (count-items arguments) 1) (get-second arguments) default-automaton-width)
        1 maximum-automaton-side))
    (define steps
      (expect-whole-number-between "the steps"
        (if (> (count-items arguments) 2) (get-third arguments) default-automaton-steps)
        1 maximum-automaton-side))
    ; Live cells white (255) on black.
    (list 'image (build-list (map-items (function (row) (floats-multiply 255 row))
                                        (build-automaton-rows rule width steps))))))

; ---- Life ----

(define default-life-rule "B3/S23")
(define minimum-life-side 64)
(define maximum-life-side 512)
(define random-life-side 128)
(define glider-rows '((0 1 0) (0 0 1) (1 1 1)))

(define describe-life-rule-problem
  (function (text) (join-texts "a rule looks like \"B3/S23\", got \"" text "\"")))

; "B36/S23" -> ((3 6) (2 3)): how many neighbours give birth, and keep a cell alive. Any case;
; a part may be empty, like "B2/S".
(define read-life-rule
  (function (text)
    (if (not (is-text text)) (fail "a rule looks like \"B3/S23\", got" (format-math text)))
    (define counts (list '() '()))
    (define part -1)
    (define position 0)
    (while (< position (count-items text))
      (define character (get-character text position))
      (if (and (= part -1) (or (= character "B") (= character "b"))) (set part 0)
      (if (and (= part 0) (= character "/")) (set part 1)
      (if (and (= part 1) (or (= character "S") (= character "s"))) (set part 2)
      (if (and (or (= part 0) (= part 2)) (contains-item (list "0" "1" "2" "3" "4" "5" "6" "7" "8") character))
          (do
            (define index (if (= part 0) 0 1))
            (define count (parse-number character))
            (define found (get-item-at counts index))
            (if (not (contains-item found count))
                (set counts (if (= index 0) (list (sort-items < (prepend count found)) (get-second counts))
                                (list (first counts) (sort-items < (prepend count found)))))))
      (if (not (= character " ")) (fail (describe-life-rule-problem text)))))))
      (set position (+ position 1)))
    (if (not (= part 2)) (fail (describe-life-rule-problem text)))
    counts))

(define write-life-rule
  (function (counts)
    (join-texts "B" (fold-items join-texts "" (map-items format-value (first counts)))
                "/S" (fold-items join-texts "" (map-items format-value (get-second counts))))))

(define describe-life-start-problem
  (function () (fail "the start is \"glider\", \"random\" or a matrix of 0 and 1")))

; Rows of 0 and 1 from "glider" or a matrix.
(define read-life-rows
  (function (start)
    (if (is-text start)
        (if (= start "glider") glider-rows
            (fail "the start is \"glider\", \"random\" or a matrix of 0 and 1, not" (join-texts "\"" start "\"")))
        (do
          (if (not (is-matrix start)) (describe-life-start-problem))
          (define rows (get-matrix-rows start))
          (map-items (function (row)
                       (map-items (function (cell)
                                    (if (not (or (= cell 0) (= cell 1))) (fail "the start has only 0 and 1, got" (format-math cell))))
                                  row))
                     rows)
          rows))))

; The rows in the middle of a square world of at least 64 cells a side, as one floats.
(define place-rows-in-world
  (function (rows side)
    (define height (count-items rows))
    (define width (count-items (first rows)))
    (define top (floor (/ (- side height) 2)))
    (define left (floor (/ (- side width) 2)))
    (floats (build-zero-floats (* top side))
            (map-items (function (row)
                         (floats (build-zero-floats left) (floats row) (build-zero-floats (- side left width))))
                       rows)
            (build-zero-floats (* (- side top height) side)))))

(define build-life-picture
  (function (side cells counts)
    (define rule (write-life-rule counts))
    (list 'picture
      (list 'json-object "kind" "life"
        "text" (join-texts "life " (format-value side) "x" (format-value side) " (" rule ")")
        "width" side "height" side "rule" rule
        "birth" (first counts) "survive" (get-second counts)
        ; One 0 or 1 per cell, row by row, or nothing for a random start.
        "cells" cells))))

(document 'life "Plots" "life(start, rule)" "The Game of Life, run by the graphics card."
  '(("start" "\"glider\", \"random\" or a matrix of 0 and 1")
   ("rule" "like \"B3/S23\": how many neighbours give birth, and keep alive. Optional"))
  "life(\"glider\")")

(define math:life
  (function (arguments)
    (if (or (< (count-items arguments) 1) (> (count-items arguments) 2))
        (fail "write life(start) or life(start, \"B3/S23\"). The start is \"glider\", \"random\" or a matrix of 0 and 1"))
    (define counts (read-life-rule (if (> (count-items arguments) 1) (get-second arguments) default-life-rule)))
    (define start (first arguments))
    (if (and (is-text start) (= start "random"))
        (build-life-picture random-life-side nothing counts)
        (do
          (define rows (read-life-rows start))
          (define side (max-of minimum-life-side (* 2 (max-of (count-items rows) (count-items (first rows))))))
          (if (> side maximum-life-side)
              (fail "the start is too big: at most" (format-value (/ maximum-life-side 2)) "cells on a side"))
          (build-life-picture side (place-rows-in-world rows side) counts)))))

(define max-of (function (a b) (if (> a b) a b)))

; ---- Bitplot ----

(document 'bitplot "Plots" "bitplot(condition, i, j, size)" "Lights the pixels (i, j) where condition holds. t is the time."
  '(("condition" "a comparison of i, j and t")
   ("i, j" "the pixel in the bottom left corner. Optional")
   ("size" "how many pixels high. Optional"))
  "bitplot(xor(i, j) < 20)")

; () or (i j size) -> (i j size), 0 0 256 when none.
(define read-bitplot-view
  (function (view)
    (if (is-empty view) (list 0 0 256)
        (do
          (if (not (and (= (count-items view) 3) (not (has-item (function (item) (not (is-number item))) view))))
              (fail "write bitplot(formula, i, j, size), with numbers"))
          (if (<= (get-third view) 0) (fail "the size of a bitplot must be above 0"))
          view))))

; The translator gives bitplot its formula as a tree, not as a value.
; bitplot(formula, i, j, size) starts at the pixel (i, j) in the bottom left corner, with
; size pixels from bottom to top.
(define math:bitplot
  (function (tree view)
    (define compiled (compile-integer-glsl tree))
    (define corner (read-bitplot-view view))
    (list 'picture
      (list 'json-object "kind" "bitplot" "text" (join-texts "bitplot " (first compiled))
        "formula" (first compiled) "glsl" (get-second compiled) "shaderHelpers" (get-third compiled) "view" corner))))
