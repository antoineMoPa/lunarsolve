; Logic on unknowns. p and q stays (and p q) when p is an unknown.
;
; A logic value is true, false, an unknown, a comparison like (< x 3), a membership (in x set), or
; a call of logic-names. The build functions decide what they can: p and false is false.
;
; An atom is a part without and, or, not...: p, or x < 3. A truth table tries true and false for
; each atom. x < 3 and x >= 3 share one atom, so one is the opposite of the other.

(define expect-logic
  (function (value)
    (if (not (is-logic value)) (fail "expected true or false, got" (format-math value)))
    value))

; ---- Building ----

(define opposite-comparisons '((== !=) (!= ==) (< >=) (>= <) (> <=) (<= >)))

(define build-not
  (function (value)
    (if (= value true) false
    (if (= value false) true
    (if (is-call-to 'not (expect-logic value)) (get-second value)
    (if (is-comparison value) (prepend (find-text-for (first value) opposite-comparisons) (rest value))
        (list 'not value)))))))

; Joins two operands of and, or. The deciding value is false for and, true for or.
(define join-logic
  (function (name deciding left right)
    (if (= left (not deciding)) (return (expect-logic right)))
    (if (or (= left deciding) (= right deciding)) (return deciding))
    (if (= (expect-logic right) (not deciding)) (return (expect-logic left)))
    (define operands (merge-roots '() (flatten-calls name (list (expect-logic left) right))))
    ; p and not p
    (if (has-item (function (operand) (contains-item operands (build-not operand))) operands) (return deciding))
    (if (is-empty (rest operands)) (first operands) (prepend name operands))))

; Plain true and false, the usual case in a program, take the short way.
(define build-and
  (function (left right)
    (if (and (= left true) (or (= right true) (= right false))) right (join-logic 'and false left right))))
(define build-or
  (function (left right)
    (if (and (= left false) (or (= right true) (= right false))) right (join-logic 'or true left right))))

(define build-implication
  (function (left right)
    (if (or (= left false) (= right true)) true
    (if (= left true) (expect-logic right)
    (if (= right false) (build-not left)
    (if (= (expect-logic left) (expect-logic right)) true
        (list 'implies left right)))))))

(define build-equivalence
  (function (left right)
    (if (= left true) (expect-logic right)
    (if (= right true) (expect-logic left)
    (if (= left false) (build-not right)
    (if (= right false) (build-not left)
    (if (= (expect-logic left) (expect-logic right)) true
        (list 'iff left right))))))))

(define build-logic
  (function (name operands)
    (if (= name 'and) (fold-items build-and true operands)
    (if (= name 'or) (fold-items build-or false operands)
    (if (= name 'not) (build-not (first operands))
    (if (= name 'implies) (build-implication (first operands) (get-second operands))
    (if (= name 'iff) (build-equivalence (first operands) (get-second operands))
        (is-member (first operands) (get-second operands)))))))))

; ---- Atoms and truth tables ----

; x >= 3 -> (x < 3, negated). Returns (atom is-negated).
(define split-atom
  (function (value)
    (if (and (is-comparison value) (contains-item '(!= > >=) (first value)))
        (if (= (first value) '>) (list (list '<= (get-second value) (get-third value)) true)
            (list (build-not value) true))
        (list value false))))

(define list-atoms
  (function (value)
    (if (or (= value true) (= value false)) '()
    (if (and (is-logic-call value) (not (is-call-to 'in value)))
        (fold-items (function (found part) (merge-roots found (list-atoms part))) '() (rest value))
        (list (first (split-atom (expect-logic value))))))))

(define sort-atoms
  (function (atoms) (sort-items (function (a b) (< (format-math a) (format-math b))) atoms)))

(define maximum-table-atoms 8)

(define list-table-atoms
  (function (value)
    (define atoms (sort-atoms (list-atoms value)))
    (if (> (count-items atoms) maximum-table-atoms)
        (fail "this logic formula has" (count-items atoms) "parts that can be true or false. The limit is" maximum-table-atoms))
    atoms))

; The value of a logic formula when atoms have the given values.
(define evaluate-logic
  (function (value atoms values)
    (if (or (= value true) (= value false)) (return value))
    (define operands (if (is-list value) (rest value) '()))
    (define evaluate (function (part) (evaluate-logic part atoms values)))
    (define name (if (is-logic-call value) (first value) nothing))
    (if (= name 'and) (return (not (has-item (function (part) (not (evaluate part))) operands))))
    (if (= name 'or) (return (has-item evaluate operands)))
    (if (= name 'not) (return (not (evaluate (first operands)))))
    (if (= name 'implies) (return (or (not (evaluate (first operands))) (evaluate (get-second operands)))))
    (if (= name 'iff) (return (= (evaluate (first operands)) (evaluate (get-second operands)))))
    (define split (split-atom value))
    (while (not (= (first atoms) (first split)))
      (set atoms (rest atoms))
      (set values (rest values)))
    (if (get-second split) (not (first values)) (first values))))

; Every way to give true or false to count atoms, false first: ((false false) (false true)...).
(define list-truth-rows
  (function (count)
    (if (= count 0) (list '())
        (do
          (define rows (list-truth-rows (- count 1)))
          (join-lists (map-items (function (row) (prepend false row)) rows)
                      (map-items (function (row) (prepend true row)) rows))))))

; The last column of the truth table, as a list of true and false.
(define list-truth-values
  (function (value atoms)
    (map-items (function (row) (evaluate-logic value atoms row)) (list-truth-rows (count-items atoms)))))

(define is-always-true
  (function (value) (not (contains-item (list-truth-values value (list-table-atoms value)) false))))

; left == right between logic formulas: true when they always agree, false when they never do.
(define compare-logic
  (function (left right)
    (define same (build-equivalence left right))
    (if (or (= same true) (= same false)) (return same))
    (define values (list-truth-values same (list-table-atoms same)))
    (if (not (contains-item values false)) true
    (if (not (contains-item values true)) false
        same))))

; ---- Writing ----

(define logic-symbols
  '((iff " \\Leftrightarrow ") (implies " \\Rightarrow ") (or " \\lor ") (and " \\land ") (in " \\in ")))

; p and (q or r): an operand with its own and, or, implies, iff gets parentheses.
(define needs-parentheses
  (function (value) (and (is-logic-call value) (not (contains-item '(not in) (first value))))))

(define write-logic
  (function (value format-part write-sign open close)
    (define name (first value))
    (define write-operand
      (function (part)
        (define text (format-part part))
        (if (needs-parentheses part) (join-texts open text close) text)))
    (if (= name 'not) (join-texts (write-sign 'not) (write-operand (get-second value)))
        (join-with (write-sign name) (map-items write-operand (rest value))))))

(define format-logic
  (function (value)
    (write-logic value format-math
      (function (name) (if (= name 'not) "not " (join-texts " " (format-value name) " ")))
      "(" ")")))

(define format-latex-logic
  (function (value)
    (write-logic value format-latex
      (function (name) (if (= name 'not) "\\lnot " (find-text-for name logic-symbols)))
      "\\left(" "\\right)")))

(map-items (function (name) (register-format name format-logic format-latex-logic)) logic-names)

; ---- Truth tables ----

(document 'truth_table "Logic" "truth_table(formula)" "Every case of a logic formula. A list of formulas gives one column each."
  '(("formula" "a formula with and, or, not, implies, iff, or a list of them"))
  "unknown p, q; truth_table(p implies q)")

(define maximum-shown-atoms 6)

(define math:truth_table
  (function (value)
    (define formulas (if (is-call-to '[] value) (rest value) (list value)))
    (define atoms (list-table-atoms (prepend 'and formulas)))
    (if (> (count-items atoms) maximum-shown-atoms) (fail "truth_table shows up to" maximum-shown-atoms "unknowns"))
    (list 'truth_table (build-list atoms) (build-list formulas))))

(define list-truth-table-rows
  (function (table)
    (define atoms (rest (get-second table)))
    (map-items
      (function (row)
        (join-lists row
          (map-items (function (formula) (evaluate-logic formula atoms row)) (rest (get-third table)))))
      (list-truth-rows (count-items atoms)))))

(define pad-center
  (function (text size) (if (< (count-items text) size) (pad-center (join-texts text " ") size) text)))

(define format-truth-table
  (function (table)
    (define titles (map-items format-math (join-lists (rest (get-second table)) (rest (get-third table)))))
    (define sizes (map-items (function (title) (if (< (count-items title) 5) 5 (count-items title))) titles))
    (define write-row
      (function (texts) (join-with "  " (combine-items pad-center texts sizes))))
    (join-with "\n"
      (prepend (write-row titles)
        (map-items (function (row) (write-row (map-items format-value row))) (list-truth-table-rows table))))))

(define format-latex-truth-table
  (function (table)
    (define atoms (rest (get-second table)))
    (define formulas (rest (get-third table)))
    (define count-atoms (count-items atoms))
    (define write-cell
      (function (value) (if value "\\textcolor{#2ba56f}{\\text{true}}" "\\textcolor{#d9822b}{\\text{false}}")))
    (join-texts "\\begin{array}{" (repeat-text "c" count-atoms) "|" (repeat-text "c" (count-items formulas)) "}"
      (join-with " & " (map-items format-latex (join-lists atoms formulas))) " \\\\ \\hline "
      (join-with " \\\\ " (map-items (function (row) (join-with " & " (map-items write-cell row))) (list-truth-table-rows table)))
      "\\end{array}")))

(define repeat-text
  (function (text count)
    (define result "")
    (while (> count 0)
      (set result (join-texts result text))
      (set count (- count 1)))
    result))

; Shows a value of the kind as a formula: text in the terminal, LaTeX in the page.
(define register-shown-kind
  (function (kind format format-as-latex)
    (register-format kind format format-as-latex)
    (register-picture-maker kind (function (value) (list 'formula (format value) (format-as-latex value))))))

(register-shown-kind 'truth_table format-truth-table format-latex-truth-table)

; ---- Examples ----

(define build-assignments
  (function (atoms row)
    (build-list (combine-items (function (atom value) (if (is-unknown atom) (list '== atom value) (if value atom (build-not atom)))) atoms row))))

(document 'find_example "Logic" "find_example(formula)" "Values that make a logic formula true, or [] when there are none. find_example(not f) is a counterexample of f."
  '(("formula" "a formula with and, or, not, implies, iff"))
  "unknown p, q; find_example(not (p implies q))")

(define math:find_example
  (function (value)
    (define atoms (list-table-atoms (expect-logic value)))
    (define rows
      (keep-items (function (row) (evaluate-logic value atoms row)) (list-truth-rows (count-items atoms))))
    (if (is-empty rows) (build-list '()) (build-assignments atoms (first rows)))))

; ---- Quantifiers ----

(document 'for_all "Logic" "for_all(x in set, condition)" "True when condition holds for every x of a range, a list or a set. for_all(x, condition) covers the real numbers. Also written ∀x,y: condition. Nested real quantifiers support polynomial identities and linear/quadratic parameter formulas. Shows a counterexample when available."
  '(("x in set" "a name and its values, like n in 0..100. Alone, x is any real number")
   ("condition" "a condition about x"))
  "for_all(n in 0..100, is_prime(n^2 + n + 41))")

(document 'there_exists "Logic" "there_exists(x in set, condition)" "True when condition holds for one x or more. there_exists(x, condition) looks in the real numbers. Also written ∃x,y: condition. Free parameters give a condition; linear and quadratic formulas include zero leading coefficients. Shows a witness when available."
  '(("x in set" "a name and its values, like n in 0..100. Alone, x is any real number")
   ("condition" "a condition about x"))
  "there_exists(n in 1..100, n^2 == 2n + 15)")

; The programs get these names from translate-quantifier. A plain call arrives here.
(define math:for_all (function (subject condition) (fail "write for_all(n in 0..10, condition)")))
(define math:there_exists (function (subject condition) (fail "write there_exists(n in 0..10, condition)")))

; What decided the last quantifier: (name value), or nothing.
(define quantifier-witness nothing)
(define quantifier-serial 0)

(define decide-quantifier
  (function (is-for-all name source test)
    (set quantifier-witness nothing)
    (if (or (is-call-to '[] source) (is-call-to 'set source))
        (decide-over-items is-for-all name (rest source) test)
    (if (is-set source)
        (do
          ; Fresh symbols keep an outer free x distinct from an inner bound x,
          ; including when a local function closes over the outer value.
          (set quantifier-serial (+ quantifier-serial 1))
          (define bound (math:make_hidden_unknown (join-texts "quantifier" (format-value quantifier-serial))))
          (define condition (expect-logic (test bound)))
          (set quantifier-witness nothing)
          (define result (decide-over-reals is-for-all bound source condition))
          (if (not (= quantifier-witness nothing))
              (set quantifier-witness (list name (get-second quantifier-witness))))
          result)
        (fail "a quantifier needs a range, a list or a set, got" (format-math source))))))

(define decide-over-items
  (function (is-for-all name items test)
    (define result is-for-all)
    (while (not (is-empty items))
      (define holds (test (first items)))
      (set result (if is-for-all (build-and result holds) (build-or result holds)))
      (if (= result (not is-for-all))
          (do (set quantifier-witness (list name (first items))) (return result)))
      (set items (rest items)))
    ; Forgets what decided a quantifier inside the condition.
    (set quantifier-witness nothing)
    result))

(define decide-over-reals
  (function (is-for-all name source condition)
    (if (= condition true) (return (or is-for-all (not (= source empty-set)))))
    (if (= condition false) (return (and is-for-all (= source empty-set))))
    (define others (keep-items (function (unknown) (not (= unknown name))) (list-variables condition)))
    (if (not (is-empty others))
        (if (= source (build-all-reals))
            (return (qe-real is-for-all name condition))
            (fail "parameterized quantifiers currently need the whole real line")))
    (define solutions (solve-condition condition name))
    (define deciding (if is-for-all (math:difference source solutions) (intersect-sets source solutions)))
    (if (= deciding empty-set) (return is-for-all))
    (set quantifier-witness (list name (pick-from-set deciding)))
    (not is-for-all)))

; for_all(...) alone on a line also says which value decided it.
(define explain-quantifier
  (function (tree value)
    (if (and (is-tree 'call tree) (contains-item '(for_all there_exists) (get-second tree))
             (or (= value true) (= value false)) (not (= quantifier-witness nothing)))
        (join-texts (format-value value) ", for example " (format-value (first quantifier-witness)) " = "
                    (format-math (get-second quantifier-witness)))
        value)))

(define get-last-item
  (function (items) (if (is-empty (rest items)) (first items) (get-last-item (rest items)))))
