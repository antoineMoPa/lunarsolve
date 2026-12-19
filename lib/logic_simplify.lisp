; The shortest and/or form of a logic formula, by the method of Quine and McCluskey, and Karnaugh
; maps.
;
; A cube is a list with true, false or any for each atom: (true any false) is a and not c. The
; prime cubes are the largest ones that hold only true cases. The answer is the cheapest choice of
; primes that covers every true case.

(load "logic.lisp")

; ---- Prime cubes ----

(define is-cube-inside
  (function (cube other)
    (not (contains-item (combine-items (function (a b) (or (= b 'any) (= a b))) cube other) false))))

(define split-in-halves
  (function (items)
    (define half (/ (count-items items) 2))
    (define start '())
    (while (> half 0)
      (set start (prepend (first items) start))
      (set items (rest items))
      (set half (- half 1)))
    (list (reverse-items start) items)))

; The primes of a list of 2^n truth values. A prime either ignores the first atom, when it fits
; both halves, or belongs to one half and is not inside a cube that ignores it.
(define list-prime-cubes
  (function (values)
    (if (not (contains-item values true)) (return '()))
    (if (= (count-items values) 1) (return (list '())))
    (define halves (split-in-halves values))
    (define shared (list-prime-cubes (combine-items (function (a b) (and a b)) (first halves) (get-second halves))))
    (define extend
      (function (value half)
        (map-items (function (cube) (prepend value cube))
          (keep-items (function (cube) (not (has-item (function (other) (is-cube-inside cube other)) shared)))
            (list-prime-cubes half)))))
    (join-lists (map-items (function (cube) (prepend 'any cube)) shared)
      (join-lists (extend true (first (rest halves))) (extend false (first halves))))))

; ---- The cheapest cover ----

(define count-literals
  (function (cube) (count-items (keep-items (function (value) (not (= value 'any))) cube))))

; Fewer literals first, then fewer cubes.
(define measure-cover
  (function (cubes) (fold-items (function (total cube) (+ total 1 (* 100 (count-literals cube)))) 0 cubes)))

(define maximum-cover-steps 400)
(define cover-steps 0)
(define best-cover nothing)

; Branches on the case that the fewest primes cover, and drops what costs more than the best.
(define search-cover
  (function (cases primes chosen cost)
    (set cover-steps (+ cover-steps 1))
    (if (and (not (= best-cover nothing))
             (or (>= cost (measure-cover best-cover)) (> cover-steps maximum-cover-steps))) (return nothing))
    (if (is-empty cases) (return (set best-cover chosen)))
    (define choices nothing)
    (map-items
      (function (case)
        (if (or (= choices nothing) (> (count-items choices) 1))
            (do (define covering (keep-items (function (prime) (is-cube-inside case prime)) primes))
                (if (or (= choices nothing) (< (count-items covering) (count-items choices))) (set choices covering)))))
      cases)
    (define count-covered
      (function (prime) (count-items (keep-items (function (case) (is-cube-inside case prime)) cases))))
    (map-items
      (function (pair)
        (define prime (get-second pair))
        (search-cover (keep-items (function (case) (not (is-cube-inside case prime))) cases)
                      primes (prepend prime chosen) (+ cost (measure-cover (list prime)))))
      (sort-items (function (a b) (> (first a) (first b)))
        (map-items (function (prime) (list (- (count-covered prime) (/ (count-literals prime) 100)) prime)) choices)))
    nothing))

; values: true, false or any for each case. any cases help to make cubes larger, and need no cover.
(define find-smallest-cover
  (function (values count-atoms)
    (define primes (list-prime-cubes (map-items (function (value) (not (= value false))) values)))
    (define cases '())
    (combine-items (function (row value) (if (= value true) (set cases (prepend row cases))))
      (list-truth-rows count-atoms) values)
    (set cover-steps 0)
    (set best-cover nothing)
    (search-cover (reverse-items cases) primes '() 0)
    (sort-items (function (a b) (< (format-value a) (format-value b))) best-cover)))

; ---- Cubes as formulas ----

(define build-cube-formula
  (function (cube atoms join-literals is-negated)
    (define literals
      (keep-items (function (literal) (not (= literal nothing)))
        (combine-items
          (function (value atom)
            (if (= value 'any) nothing (if (= value is-negated) (build-not atom) atom)))
          cube atoms)))
    (if (= join-literals 'and) (fold-items build-and true literals) (fold-items build-or false literals))))

; The shorter of (a and b) or c, and (a or b) and c.
(define build-shortest-formula
  (function (values atoms)
    (define size (count-items atoms))
    (if (not (contains-item values false)) (return true))
    (if (not (contains-item values true)) (return false))
    (define sum (find-smallest-cover values size))
    (define product
      (find-smallest-cover (map-items (function (value) (if (= value 'any) 'any (not value))) values) size))
    (if (<= (measure-cover sum) (measure-cover product))
        (fold-items build-or false (map-items (function (cube) (build-cube-formula cube atoms 'and false)) (order-cubes sum)))
        (fold-items build-and true (map-items (function (cube) (build-cube-formula cube atoms 'or true)) (order-cubes product))))))

; Short terms first, then in the order of the atoms.
(define order-cubes
  (function (cubes)
    (define write-cube
      (function (cube)
        (join-with "" (prepend (format-value (count-literals cube))
                        (map-items (function (value) (if (= value 'any) "3" (if value "1" "2"))) cube)))))
    (sort-items (function (a b) (< (write-cube a) (write-cube b))) cubes)))

; simplify(formula) of a logic formula. Long formulas stay as they are.
(define simplify-logic
  (function (value)
    (define tidy (simplify-atoms value))
    (if (not (is-logic-call tidy)) (return tidy))
    (define atoms (sort-atoms (list-atoms tidy)))
    (if (or (is-call-to 'in tidy) (> (count-items atoms) maximum-table-atoms)) (return tidy))
    (build-shortest-formula (list-truth-values tidy atoms) atoms)))

(define simplify-atoms
  (function (value)
    (if (and (is-logic-call value) (not (is-call-to 'in value)))
        (build-logic (first value) (map-items simplify-atoms (rest value)))
    (if (is-comparison value) (math:simplify value) value))))

; ---- Minterms ----

(define expect-atom-list
  (function (name unknowns)
    (define atoms (get-list-items unknowns))
    (if (or (is-empty atoms) (has-item (function (atom) (not (is-unknown atom))) atoms))
        (fail name "needs a list of unknowns, like [a, b, c]"))
    (if (> (count-items atoms) maximum-table-atoms) (fail name "works with up to" maximum-table-atoms "unknowns"))
    atoms))

; Cases 0, 1, 2... are the rows of the truth table: in case 5 of [a, b, c], a and c are true.
(define build-case-values
  (function (name cases free-cases count)
    (define last (- (raise-number 2 count) 1))
    (map-items
      (function (case)
        (if (not (and (is-integer case) (>= case 0) (<= case last)))
            (fail name "expects case numbers from 0 to" last "for" count "unknowns, got" (format-math case))))
      (join-lists cases free-cases))
    (map-items
      (function (case) (if (contains-item free-cases case) 'any (contains-item cases case)))
      (get-list-items (math:range (list 0 last))))))

(document 'from_minterms "Logic" "from_minterms(cases, unknowns, free_cases)" "The shortest logic formula that is true in the given cases, by the Quine-McCluskey method. Case 5 of [a, b, c] is 101 in binary: a and c are true."
  '(("cases" "the numbers of the true cases, from 0")
   ("unknowns" "a list, like [a, b, c]. The first one is the highest bit")
   ("free_cases" "cases where the value does not matter. Optional: []"))
  "unknown a, b, c, d; from_minterms([0, 2, 5, 7, 8, 10, 13, 15], [a, b, c, d])")

(define math:from_minterms
  (function (cases unknowns free-cases)
    (define atoms (expect-atom-list "from_minterms" unknowns))
    (build-shortest-formula
      (build-case-values "from_minterms" (get-list-items cases) (get-list-items free-cases) (count-items atoms)) atoms)))

(document 'minterms "Logic" "minterms(formula)" "The numbers of the cases where a logic formula is true, with its unknowns in alphabetical order."
  '(("formula" "a formula with and, or, not, implies, iff"))
  "unknown a, b, c; minterms(a and (b or c))")

(define math:minterms
  (function (value)
    (define case -1)
    (define found '())
    (map-items
      (function (holds) (do (set case (+ case 1)) (if holds (set found (prepend case found)))))
      (list-truth-values value (list-table-atoms (expect-logic value))))
    (build-list (reverse-items found))))

; ---- Karnaugh maps ----

(document 'karnaugh "Logic" "karnaugh(formula, unknowns)" "The Karnaugh map of a logic formula with 2 to 4 unknowns. Each color is one term of the shortest or-form."
  '(("formula" "a formula with and, or, not, implies, iff")
   ("unknowns" "optional: the unknowns and their order, like [a, b, c]. Also shows those that formula does not need"))
  "unknown a, b, c, d; karnaugh((b and d) or (not b and not d), [a, b, c, d])")

(define math:karnaugh
  (function (value unknowns)
    (define needed (list-table-atoms (expect-logic value)))
    (define atoms (if (= unknowns '([])) needed (expect-atom-list "karnaugh" unknowns)))
    (map-items
      (function (atom) (if (not (contains-item atoms atom)) (fail "the list of karnaugh does not list" (format-math atom))))
      needed)
    (define size (count-items atoms))
    (if (or (< size 2) (> size 4)) (fail "karnaugh needs a formula with 2 to 4 unknowns, got" size))
    (list 'karnaugh value (build-list atoms))))

; Neighbors differ by one atom: 00 01 11 10.
(define list-gray-rows
  (function (count)
    (if (= count 1) '((false) (true)) '((false false) (false true) (true true) (true false)))))

(define format-bits
  (function (row) (join-with "" (map-items (function (value) (if value "1" "0")) row))))

; Returns (row-atoms column-atoms rows columns cover get-value).
(define describe-karnaugh
  (function (map)
    (define atoms (rest (get-third map)))
    (define size (count-items atoms))
    (define row-count (if (= size 4) 2 1))
    (define row-atoms (if (= size 4) (list (first atoms) (get-second atoms)) (list (first atoms))))
    (define column-atoms (if (= size 4) (rest (rest atoms)) (rest atoms)))
    (define values (list-truth-values (get-second map) atoms))
    (list row-atoms column-atoms (list-gray-rows row-count) (list-gray-rows (count-items column-atoms))
      (if (contains-item values true) (order-cubes (find-smallest-cover values size)) '())
      (function (row) (evaluate-logic (get-second map) atoms row)))))

(define write-karnaugh-corner
  (function (parts write-name)
    (define write-names (function (atoms) (join-with "" (map-items write-name atoms))))
    (list (write-names (first parts)) (write-names (get-second parts)))))

(define format-karnaugh
  (function (map)
    (define parts (describe-karnaugh map))
    (define others (rest (rest parts)))
    (define get-value (get-item-at parts 5))
    (define corner (join-with "\\" (write-karnaugh-corner parts format-math)))
    (define size (if (< (count-items corner) 2) 2 (count-items corner)))
    (join-with "\n"
      (prepend (join-with "  " (prepend (pad-center corner size) (map-items format-bits (get-second others))))
        (map-items
          (function (row)
            (join-with "  "
              (prepend (pad-center (format-bits row) size)
                (map-items
                  (function (column) (pad-center (if (get-value (join-lists row column)) "1" "0") (count-items column)))
                  (get-second others)))))
          (first others))))))

(define karnaugh-colors '("#e76624" "#338ced" "#00a888" "#b45ad6" "#d28e05" "#e0457b" "#5f7d2b" "#8a6d5a"))

(define format-latex-karnaugh
  (function (map)
    (define parts (describe-karnaugh map))
    (define others (rest (rest parts)))
    (define cover (get-third others))
    (define get-value (get-item-at parts 5))
    (define atoms (rest (get-third map)))
    (define corner (write-karnaugh-corner parts format-latex))
    ; One colored dot per term that holds the cell.
    (define write-marks
      (function (row)
        (define colors karnaugh-colors)
        (define marks "")
        (map-items
          (function (cube)
            (if (is-cube-inside row cube)
                (set marks (join-texts marks "\\textcolor{" (first colors) "}{\\bullet}")))
            (set colors (if (is-empty (rest colors)) karnaugh-colors (rest colors))))
          cover)
        marks))
    (define colors karnaugh-colors)
    (define legend
      (map-items
        (function (cube)
          (define text (join-texts "\\textcolor{" (first colors) "}{\\bullet\\; "
                                   (format-latex (build-cube-formula cube atoms 'and false)) "}"))
          (set colors (if (is-empty (rest colors)) karnaugh-colors (rest colors)))
          text)
        cover))
    (join-texts "\\begin{array}{c|" (repeat-text "c|" (count-items (get-second others))) "}"
      (first corner) "\\backslash " (get-second corner) " & "
      (join-with " & " (map-items format-bits (get-second others))) " \\\\ \\hline "
      (join-with " \\\\ \\hline "
        (map-items
          (function (row)
            (join-with " & "
              (prepend (format-bits row)
                (map-items
                  (function (column)
                    (define case (join-lists row column))
                    (if (get-value case) (join-texts "1\\," (write-marks case)) "\\textcolor{#8a909c}{0}"))
                  (get-second others)))))
          (first others)))
      " \\\\ \\hline \\end{array}\\qquad \\begin{array}{l}" (join-with " \\\\ " legend) "\\end{array}")))

(register-shown-kind 'karnaugh format-karnaugh format-latex-karnaugh)
