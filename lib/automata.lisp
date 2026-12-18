; Cellular automata and the bit explorer. The work is native (crates/plotting/src/automata/).
;
;   automaton(30)                   an elementary rule (0 to 255) from one live cell: an image
;   automaton(110, 201, 100)        width 201, 100 steps
;   life("glider")                  Game of Life, drawn and animated by the page
;   life([[0, 1, 0], [0, 0, 1], [1, 1, 1]], "B3/S23")
;   bitplot(mod(xor(i, j), j // i) < 1)   a condition on the pixel (i, j) and the time t
;   bitplot(xor(i, j) < 20, 0, 0, 256)     also where to start looking, and how much

(define default-automaton-width 201)
(define default-automaton-steps 100)

(document 'automaton "Plots" "automaton(rule, width, steps)" "A Wolfram elementary automaton from one cell, as an image."
  '(("rule" "the rule, 0 to 255")
   ("width" "cells per row. Optional")
   ("steps" "how many rows. Optional"))
  "automaton(30)")

(define math:automaton
  (function (arguments)
    (if (or (< (count-items arguments) 1) (> (count-items arguments) 3))
        (fail "write automaton(rule), automaton(rule, width) or automaton(rule, width, steps)"))
    (define width
      (if (> (count-items arguments) 1) (get-second arguments) default-automaton-width))
    (define steps
      (if (> (count-items arguments) 2) (get-third arguments) default-automaton-steps))
    (automata-build-automaton (first arguments) width steps)))

(define default-life-rule "B3/S23")

(document 'life "Plots" "life(start, rule)" "The Game of Life, run by the graphics card."
  '(("start" "\"glider\", \"random\" or a matrix of 0 and 1")
   ("rule" "like \"B3/S23\": how many neighbours give birth, and keep alive. Optional"))
  "life(\"glider\")")

(define math:life
  (function (arguments)
    (if (or (< (count-items arguments) 1) (> (count-items arguments) 2))
        (fail "write life(start) or life(start, \"B3/S23\"). The start is \"glider\", \"random\" or a matrix of 0 and 1"))
    (automata-check-life (first arguments)
      (if (> (count-items arguments) 1) (get-second arguments) default-life-rule))))

(document 'bitplot "Plots" "bitplot(condition, i, j, size)" "Lights the pixels (i, j) where condition holds. t is the time."
  '(("condition" "a comparison of i, j and t")
   ("i, j" "the pixel in the bottom left corner. Optional")
   ("size" "how many pixels high. Optional"))
  "bitplot(xor(i, j) < 20)")

; The translator gives bitplot its formula as a tree, not as a value.
; bitplot(formula, i, j, size) starts at the pixel (i, j) in the bottom left corner, with
; size pixels from bottom to top.
(define math:bitplot
  (function (tree view) (automata-compile-bitplot tree view)))
