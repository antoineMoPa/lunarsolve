; integrate(formula, x, a, b): the exact integral between two bounds.
;
; It finds an antiderivative F and takes F(b) - F(a). Where the formula or F is singular, the
; interval is cut there, and each piece uses limits. So integrate(1/x^2, x, -1, 1) is infinity,
; not -2. A numeric integral then checks the answer.

(load "limits.lisp")

(define checked-digits 1/1000000)

; The formulas that must not be 0: what stands below a fraction bar or inside a logarithm.
(define list-singular-parts
  (function (formula x)
    (if (or (not (is-list formula)) (not (contains-variable formula x))) (return '()))
    (define own
      (if (and (is-call-to '^ formula) (is-number (get-third formula)) (< (get-third formula) 0))
          (list (get-second formula))
      (if (is-call-to 'ln formula)
          (list (if (is-call-to 'abs (get-second formula)) (get-second (get-second formula)) (get-second formula)))
          '())))
    (fold-items (function (found part) (merge-roots found (list-singular-parts part x)))
      (keep-items (function (part) (contains-variable part x)) own)
      (rest formula))))

(define convert-bound-to-number
  (function (bound)
    (if (is-infinity bound) 1000000000000000
    (if (is-minus-infinity bound) -1000000000000000
        (approximate-formula bound 15)))))

; The zeros of part between two numbers: exact ones for polynomials and for sin and cos.
(define list-zeros-between
  (function (part x low high)
    (define coefficients (list-polynomial-coefficients part x))
    (define is-between
      (function (root)
        (define number (approximate-formula root 15))
        (and (is-number number) (> number low) (< number high))))
    (if (not (= coefficients nothing)) (return (keep-items is-between (solve-polynomial coefficients))))
    (if (is-call-to 'exp part) (return '()))
    (if (is-call-to '* part)
        (return (fold-items (function (found factor) (merge-roots found (list-zeros-between factor x low high)))
                  '() (keep-items (function (factor) (contains-variable factor x)) (rest part)))))
    (if (is-call-to '^ part) (return (list-zeros-between (get-second part) x low high)))
    (if (or (is-call-to 'sin part) (is-call-to 'cos part))
        (do
          (define inside (get-second part))
          (define slope (math:simplify (math:derive inside x)))
          (if (and (not (contains-variable slope x)) (is-number (approximate-formula slope 15))
                   (< (- high low) 10000))
              (do
                (define start (if (is-call-to 'sin part) 0 1/2))
                (define count-turns
                  (function (position)
                    (subtract (approximate-formula (divide (math:replace inside x position) 'π) 15) start)))
                (define first-turn (count-turns low))
                (define last-turn (count-turns high))
                (define turn (floor (if (< first-turn last-turn) first-turn last-turn)))
                (define end (if (< first-turn last-turn) last-turn first-turn))
                (define offset (math:replace inside x 0))
                (define roots '())
                (while (<= turn end)
                  (set roots (prepend (math:simplify (divide (subtract (multiply (+ turn start) 'π) offset) slope)) roots))
                  (set turn (+ turn 1)))
                (return (keep-items is-between roots))))))
    '()))

; Functions with another formula on each side of a 0 of what they hold.
(define piecewise-names '(abs relu step))

(define list-piecewise-parts
  (function (formula x)
    (keep-items
      (function (part)
        (and (is-list part) (contains-item piecewise-names (first part)) (contains-variable part x)))
      (rest (math:list_parts formula)))))

; What abs(u), relu(u) or step(u) is where u is above 0, or below it.
(define pick-piece
  (function (part is-above-zero)
    (define inside (get-second part))
    (if (is-call-to 'abs part) (if is-above-zero inside (multiply -1 inside))
    (if (is-call-to 'relu part) (if is-above-zero inside 0)
        (if is-above-zero 1 0)))))

; Every 0 between two numbers. Fails when solve cannot find them, because a missing one gives a
; wrong integral.
(define list-crossings
  (function (inside x low high)
    (if (or (not (= (list-polynomial-coefficients inside x) nothing))
            (contains-call-to 'sin inside x) (contains-call-to 'cos inside x))
        (list-zeros-between inside x low high)
        (keep-items
          (function (root) (do (define place (find-real-value root)) (and (> place low) (< place high))))
          (list-real-zeros inside x)))))

; abs(u) is u or -u between two zeros of u, so each stretch gets a formula without it.
(define integrate-by-pieces
  (function (formula x a b low high)
    (define parts (list-piecewise-parts formula x))
    (define zeros
      (fold-items (function (found part) (merge-roots found (list-crossings (get-second part) x low high))) '() parts))
    (define total 0)
    (define start a)
    (map-items
      (function (end)
        (define middle (pick-between start end))
        (define piece formula)
        (define left (list-piecewise-parts piece x))
        (while (not (is-empty left))
          (define part (first left))
          (define sign (approximate-formula (math:replace (get-second part) x middle) 15))
          (if (not (is-number sign)) (fail "cannot find the sign of" (format-math (get-second part))))
          (set piece (math:simplify (math:replace piece part (pick-piece part (>= sign 0)))))
          (set left (list-piecewise-parts piece x)))
        (define value (integrate-between piece x start end))
        (if (and (is-infinite total) (is-infinite value) (not (= total value))) (fail "this integral does not converge"))
        (if (not (is-infinite total)) (set total (if (is-infinite value) value (add total value))))
        (set start end))
      (join-lists (sort-items (function (left right) (< (approximate-formula left 15) (approximate-formula right 15))) zeros)
                  (list b)))
    (math:simplify total)))

; What F tends to at the end of a piece. side is 1 at its start and -1 at its end.
(define evaluate-at-bound
  (function (antiderivative x bound side singular-parts)
    (define is-singular
      (or (is-infinite bound)
          (has-item (function (part) (= (math:simplify (math:replace part x bound)) 0)) singular-parts)))
    (if (not is-singular) (math:simplify (math:replace antiderivative x bound))
        (do
          (define value (find-limit antiderivative x bound side))
          (if (= value nothing)
              (fail (join-texts "cannot integrate up to " (format-math bound) ": " (explain-limit-problem))))
          value))))

(define subtract-ends
  (function (high low)
    (if (is-infinite high)
        (if (= high low) (fail "this integral does not converge") high)
    (if (is-infinite low) (multiply -1 low)
        (subtract high low)))))

(define integrate-between
  (function (formula x a b)
    (if (not (is-unknown x))
        (fail "write integrate(formula, x, a, b), like integrate(x^2, x, 0, 1)"))
    (expect-formula a)
    (expect-formula b)
    (if (= a b) (return 0))
    (define low (convert-bound-to-number a))
    (define high (convert-bound-to-number b))
    (define has-numbers (and (is-number low) (is-number high)))
    (if (and has-numbers (> low high)) (return (multiply -1 (integrate-between formula x b a))))
    (define clean (math:simplify (expect-formula formula)))
    (if (and has-numbers (not (is-empty (list-piecewise-parts clean x))))
        (return (integrate-by-pieces clean x a b low high)))
    (define antiderivative (math:find_integral clean x 4))
    (if (= antiderivative nothing) (set antiderivative (math:find_integral (math:expand clean) x 4)))
    (if (= antiderivative nothing)
        (fail (join-texts "cannot integrate " (format-math formula) " exactly yet. For a decimal, write integral("
                (format-math formula) ", " (format-math a) ", " (format-math b) ")")))
    (set antiderivative (math:simplify antiderivative))
    (define singular-parts
      (merge-roots (list-singular-parts clean x) (list-singular-parts antiderivative x)))
    (define cuts
      (if (not has-numbers) '()
          (sort-items (function (left right) (< (approximate-formula left 15) (approximate-formula right 15)))
            (fold-items (function (found part) (merge-roots found (list-zeros-between part x low high)))
              '() singular-parts))))
    (define total 0)
    (define start a)
    (map-items
      (function (end)
        (define piece
          (subtract-ends (evaluate-at-bound antiderivative x end -1 singular-parts)
                         (evaluate-at-bound antiderivative x start 1 singular-parts)))
        (if (and (is-infinite total) (is-infinite piece) (not (= total piece)))
            (fail "this integral does not converge"))
        (if (not (is-infinite total)) (set total (if (is-infinite piece) piece (add total piece))))
        (set start end))
      (join-lists cuts (list b)))
    (define result (math:simplify total))
    (if (and has-numbers (is-empty cuts) (not (is-infinite a)) (not (is-infinite b)) (not (is-infinite result))
             (= (list-variables clean) (list x))
             (not (has-item (function (part) (or (= (math:simplify (math:replace part x a)) 0)
                                                 (= (math:simplify (math:replace part x b)) 0))) singular-parts)))
        (check-integral result (integrate-numerically clean x low high) formula))
    result))

; The exact and the numeric answers must agree.
(define check-integral
  (function (exact numeric formula)
    (define difference (approximate-formula (subtract exact numeric) 15))
    (if (and (is-number difference)
             (> (get-size difference) (* checked-digits (+ 1 (get-size numeric)))))
        (fail (join-texts "cannot integrate " (format-math formula)
                " exactly between these bounds. For a decimal, use integral")))))
