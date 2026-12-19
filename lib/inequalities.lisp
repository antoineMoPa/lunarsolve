; Solves conditions about one real unknown: inequalities, and what and, or, not make of them.
; The answer is a set: solve(x^2 < 4) is (-2, 2).
;
; The sign of left - right can change only at its zeros, and where it is singular: a 0 below a
; fraction bar, inside ln, inside a root or inside abs. One test between neighbors decides each
; stretch.

(load "sets.lisp")

(define is-order-comparison
  (function (value) (and (is-comparison value) (not (= (first value) '==)))))

; The formulas whose zeros can change the sign of formula, apart from formula itself.
(define list-breaking-parts
  (function (formula x)
    (if (or (not (is-list formula)) (not (contains-variable formula x))) (return '()))
    (define inside (get-second formula))
    (define own
      (if (and (is-call-to '^ formula) (contains-variable inside x) (is-number (get-third formula))
               (or (< (get-third formula) 0) (not (is-integer (get-third formula)))))
          (list inside)
      (if (and (or (is-call-to 'ln formula) (is-call-to 'abs formula) (is-call-to 'step formula) (is-call-to 'relu formula))
               (contains-variable inside x))
          (list inside)
      (if (is-call-to 'asin formula) (list (subtract inside 1) (add inside 1)) '()))))
    (fold-items (function (found part) (merge-roots found (list-breaking-parts part x))) own (rest formula))))

; abs(u) -> u and -u: one formula without abs for each choice of signs.
(define remove-absolute-values
  (function (formula)
    (define found (keep-items (function (part) (is-call-to 'abs part)) (rest (math:list_parts formula))))
    (if (is-empty found) (return (list formula)))
    (define part (get-last-item found))
    (join-lists
      (remove-absolute-values (math:replace formula part (get-second part)))
      (remove-absolute-values (math:replace formula part (multiply -1 (get-second part)))))))

(define maximum-absolute-values 5)

(define list-real-zeros
  (function (formula x)
    (define parts (keep-items (function (part) (is-call-to 'abs part)) (rest (math:list_parts formula))))
    (if (> (count-items parts) maximum-absolute-values) (fail "solve handles up to" maximum-absolute-values "absolute values"))
    (keep-items (function (root) (not (= (find-real-value root) nothing)))
      (fold-items
        (function (found choice)
          (define clean (math:simplify choice))
          (if (contains-variable clean x) (merge-roots found (solve-formula clean x)) found))
        '() (remove-absolute-values formula)))))

(define solve-comparison
  (function (comparison x)
    (define formula (subtract (get-second comparison) (get-third comparison)))
    (if (or (contains-call-to 'sin formula x) (contains-call-to 'cos formula x))
        (fail "solve cannot handle inequalities with sin and cos yet: they repeat without end"))
    (define breaking (list-breaking-parts formula x))
    (define bounds
      (fold-items (function (found part) (merge-roots found (list-real-zeros part x)))
        (list-real-zeros formula x) breaking))
    (define name (first comparison))
    (define is-exact-zero
      (function (bound part) (= (math:simplify (math:replace part x bound)) 0)))
    (build-set-where bounds
      (function (number bound)
        (define value
          (if (= bound nothing) (find-real-value (math:replace formula x number))
              ; A 0 below a fraction bar or inside ln leaves no value. Elsewhere the formula has one.
              (if (has-item (function (part) (is-exact-zero bound part)) (list-singular-parts formula x)) nothing
              (if (= (math:simplify (math:replace formula x bound)) 0) 0
                  (find-real-value (math:replace formula x bound))))))
        (if (= value nothing) false
            (do
              (define clean (if (< (get-size value) 1/1000000000000) (if (= bound nothing) value 0) value))
              (= ((find-text-for name (list (list '< <) (list '<= <=) (list '> >) (list '>= >=) (list '== =)
                                             (list '!= (function (a b) (not (= a b))))))
                  clean 0) true)))))))

(define contains-call-to
  (function (name formula x)
    (has-item (function (part) (and (is-call-to name part) (contains-variable part x))) (rest (math:list_parts formula)))))

; The real numbers x for which a logic formula holds.
(define solve-condition
  (function (condition x)
    (if (= condition true) (build-all-reals)
    (if (= condition false) empty-set
    (if (is-comparison condition)
        (if (contains-variable condition x) (solve-comparison condition x)
            (fail "cannot decide if" (format-math condition)))
    (if (is-call-to 'in condition)
        (if (= (get-second condition) x) (get-third condition)
            (fail "solve understands x in set only for x alone"))
    (if (not (is-logic-call condition)) (fail "expected a condition, got" (format-math condition))
        (do
          (define parts (map-items (function (part) (solve-condition part x)) (rest condition)))
          (define name (first condition))
          (if (= name 'and) (fold-items intersect-sets (build-all-reals) parts)
          (if (= name 'or) (fold-items math:union empty-set parts)
          (if (= name 'not) (math:complement (first parts))
          (if (= name 'implies) (math:union (math:complement (first parts)) (get-second parts))
              (math:complement (math:symmetric_difference (first parts) (get-second parts)))))))))))))))

; solve(x^2 < 4): called by math:solve for everything but equations.
(define solve-inequality
  (function (condition x)
    (define unknowns (list-variables condition))
    (if (= x nothing)
        (if (= (count-items unknowns) 1) (set x (first unknowns))
            (fail "name the unknown to solve for, like solve(x^2 < 4, x)")))
    (expect-unknown x)
    (define others (keep-items (function (unknown) (not (= unknown x))) unknowns))
    (if (not (is-empty others))
        (fail (join-texts "an inequality needs numbers besides " (format-math x) ", and this one holds " (format-math (first others)))))
    (solve-condition condition x)))
